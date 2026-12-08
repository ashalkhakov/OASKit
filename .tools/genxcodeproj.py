#!/usr/bin/env python3
"""Write OASKit.xcodeproj from the same source lists the GNUmakefiles use.

    python3 .tools/genxcodeproj.py

Regenerate after adding a source file rather than editing project.pbxproj by
hand; object ids are derived from names, so the output is stable and diffs
stay small. GNUstep does not read any of this -- it builds with make.
"""
import hashlib
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def oid(*parts):
    return hashlib.md5("/".join(parts).encode()).hexdigest()[:24].upper()


def make_list(path, var):
    text = open(os.path.join(ROOT, path)).read().replace("\\\n", " ")
    m = re.search(r"^%s\s*\+?=\s*(.*)$" % re.escape(var), text, re.M)
    return m.group(1).split()


SOURCES = make_list("GNUmakefile", "OASKit_OBJC_FILES")       # Source/OASKit/X.m
# OASRuntime's, its system the Apple one (Source/OASRuntime/apple).
RT_SOURCES = [p.replace("/gnustep/", "/apple/") for p in make_list("GNUmakefile", "OASRuntime_OBJC_FILES")]
RT_HEADERS = make_list("GNUmakefile", "OASRuntime_HEADER_FILES")
C_SOURCES = make_list("GNUmakefile", "OASKit_C_FILES")        # ThirdParty/libyaml/src/X.c
HEADERS = make_list("GNUmakefile", "OASKit_HEADER_FILES")     # X.h
TESTS = make_list("Tests/GNUmakefile", "OASKitTests_OBJC_FILES")  # X.m
CLIENTS = make_list("Tests/GNUmakefile", "OASKitTests_OPENAPI_FILES")  # Clients/X.yaml
CLIENT_PREFIX = make_list("Tests/GNUmakefile", "OASKitTests_OPENAPI_PREFIX")[0]
TOOL_SOURCES = make_list("Tools/GNUmakefile", "oas-gen_OBJC_FILES")  # X.m
# libyaml's flags, as the GNUmakefile gives them: its definitions for the
# target, the rest for its files.
YAML_FLAGS = '-fvisibility=hidden -Wno-unused-value -Wno-shorten-64-to-32 -Wno-comma -Wno-strict-prototypes -Wno-conditional-uninitialized'
YAML_DEFINITIONS = ('("$(inherited)", YAML_DECLARE_STATIC, "YAML_VERSION_MAJOR=0", "YAML_VERSION_MINOR=2", '
                    '"YAML_VERSION_PATCH=5", "YAML_VERSION_STRING=\\\\\\"0.2.5\\\\\\"")')

objects = {}
project_id = oid("project")
CONFIGS = ["Common.xcconfig", "Debug.xcconfig", "Release.xcconfig"]


def add(ident, comment, fields):
    objects[ident] = (comment, fields)
    return ident


def q(s):
    if re.match(r"^[A-Za-z0-9_./$]+$", s):
        return s
    return '"%s"' % s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def ftype(name):
    return {".m": "sourcecode.c.objc", ".c": "sourcecode.c.c", ".h": "sourcecode.c.h",
            ".xcconfig": "text.xcconfig", ".py": "text.script.python", ".yaml": "text.yaml",
            ".make": "sourcecode.make"}.get(os.path.splitext(name)[1], "text")


def fileref(path, name, kind):
    return add(oid("ref", path), name, [
        ("isa", "PBXFileReference"),
        ("lastKnownFileType", kind),
        ("name", q(name)),
        ("path", q(path)),
        ("sourceTree", '"<group>"'),
    ])


def folderref(path, name):
    return add(oid("ref", path), name, [
        ("isa", "PBXFileReference"),
        ("lastKnownFileType", "folder"),
        ("name", q(name)),
        ("path", q(path)),
        ("sourceTree", '"<group>"'),
    ])


def product(name, ext, kind):
    return add(oid("product", name), name + ext, [
        ("isa", "PBXFileReference"),
        ("explicitFileType", kind),
        ("includeInIndex", "0"),
        ("path", q(name + ext)),
        ("sourceTree", "BUILT_PRODUCTS_DIR"),
    ])


def buildfile(target, ref, comment, settings=None):
    fields = [("isa", "PBXBuildFile"), ("fileRef", "%s /* %s */" % (ref, comment))]
    if settings:
        fields.append(("settings", settings))
    return add(oid("build", target, ref), comment, fields)


def names(ids):
    return ["%s /* %s */" % (i, objects[i][0]) for i in ids]


def phase(isa, target, name, files):
    return add(oid("phase", target, isa), name, [
        ("isa", isa),
        ("buildActionMask", "2147483647"),
        ("files", names(files)),
        ("runOnlyForDeploymentPostprocessing", "0"),
    ])


def group(key, name, children, path=None):
    fields = [("isa", "PBXGroup"), ("children", names(children))]
    if name:
        fields.append(("name", q(name)))
    if path:
        fields.append(("path", q(path)))
    fields.append(("sourceTree", '"<group>"'))
    return add(oid("group", key), name or "", fields)


cfg_refs = {c: fileref("Xcode/Configs/" + c, c, "text.xcconfig") for c in CONFIGS}

# ---------------------------------------------------------------- files
src_refs = [fileref(p, os.path.basename(p), ftype(p)) for p in SOURCES]
c_refs = [fileref(p, os.path.basename(p), ftype(p)) for p in C_SOURCES]
header_refs = [fileref("Source/OASKit/include/OASKit/" + h, h, ftype(h)) for h in HEADERS]
private_headers = sorted(os.path.basename(p) for p in os.listdir(os.path.join(ROOT, "Source/OASKit")) if p.endswith(".h"))
private_refs = [fileref("Source/OASKit/" + h, h, ftype(h)) for h in private_headers]
rt_src_refs = [fileref(p, os.path.relpath(p, "Source/OASRuntime"), ftype(p)) for p in RT_SOURCES]
rt_header_refs = [fileref("Source/OASRuntime/include/OASRuntime/" + h, h, ftype(h)) for h in RT_HEADERS]
rt_private_headers = sorted(p for p in os.listdir(os.path.join(ROOT, "Source/OASRuntime")) if p.endswith(".h"))
rt_private_refs = [fileref("Source/OASRuntime/" + h, h, ftype(h)) for h in rt_private_headers]
security = add(oid("ref", "Security.framework"), "Security.framework", [
    ("isa", "PBXFileReference"),
    ("lastKnownFileType", "wrapper.framework"),
    ("name", "Security.framework"),
    ("path", "System/Library/Frameworks/Security.framework"),
    ("sourceTree", "SDKROOT"),
])
test_refs = [fileref("Tests/" + t, t, ftype(t)) for t in TESTS]
test_support = [fileref("Tests/" + h, h, ftype(h)) for h in sorted(p for p in os.listdir(os.path.join(ROOT, "Tests")) if p.endswith(".h"))]
fixtures = folderref("Tests/Fixtures", "Fixtures")
client_refs = [fileref("Tests/" + c, os.path.basename(c), ftype(c)) for c in CLIENTS]
CLIENT_NAMES = [os.path.basename(c).split(".")[0] for c in CLIENTS]
generated_refs = [add(oid("ref", "generated", n), n + ".m", [
    ("isa", "PBXFileReference"),
    ("lastKnownFileType", "sourcecode.c.objc"),
    ("path", q(n + ".m")),
    ("sourceTree", "DERIVED_FILE_DIR"),
]) for n in CLIENT_NAMES]
tool_refs = [fileref("Tools/" + t, t, ftype(t)) for t in TOOL_SOURCES] + [fileref("Tools/oaskit.make", "oaskit.make", "sourcecode.make")]

p_fw = product("OASKit", ".framework", "wrapper.framework")
p_rt = product("OASRuntime", ".framework", "wrapper.framework")
p_tests = product("OASKitTests", ".xctest", "wrapper.cfbundle")
p_gen = product("oas-gen", "", "compiled.mach-o.executable")

# ---------------------------------------------------------------- phases
fw_headers = phase("PBXHeadersBuildPhase", "OASKit", "Headers",
                   [buildfile("OASKit", r, objects[r][0], "{ATTRIBUTES = (Public, ); }") for r in header_refs])
fw_sources = phase("PBXSourcesBuildPhase", "OASKit", "Sources",
                   [buildfile("OASKit", r, objects[r][0]) for r in src_refs]
                   + [buildfile("OASKit", r, objects[r][0], '{COMPILER_FLAGS = "%s"; }' % YAML_FLAGS) for r in c_refs])
fw_frameworks = phase("PBXFrameworksBuildPhase", "OASKit", "Frameworks",
                      [buildfile("OASKit", p_rt, "OASRuntime.framework")])
rt_headers = phase("PBXHeadersBuildPhase", "OASRuntime", "Headers",
                   [buildfile("OASRuntime", r, objects[r][0], "{ATTRIBUTES = (Public, ); }") for r in rt_header_refs])
rt_sources = phase("PBXSourcesBuildPhase", "OASRuntime", "Sources",
                   [buildfile("OASRuntime", r, objects[r][0]) for r in rt_src_refs])
rt_frameworks = phase("PBXFrameworksBuildPhase", "OASRuntime", "Frameworks",
                      [buildfile("OASRuntime", security, "Security.framework")])

t_sources = phase("PBXSourcesBuildPhase", "OASKitTests", "Sources",
                  [buildfile("OASKitTests", r, objects[r][0]) for r in generated_refs + test_refs])
t_frameworks = phase("PBXFrameworksBuildPhase", "OASKitTests", "Frameworks",
                     [buildfile("OASKitTests", p_fw, "OASKit.framework"),
                      buildfile("OASKitTests", p_rt, "OASRuntime.framework")])
t_resources = phase("PBXResourcesBuildPhase", "OASKitTests", "Resources",
                    [buildfile("OASKitTests", fixtures, "Fixtures")])
gen_sources = phase("PBXSourcesBuildPhase", "oas-gen", "Sources",
                    [buildfile("oas-gen", r, objects[r][0]) for r in tool_refs if objects[r][0].endswith(".m")])
gen_frameworks = phase("PBXFrameworksBuildPhase", "oas-gen", "Frameworks",
                       [buildfile("oas-gen", p_fw, "OASKit.framework"),
                        buildfile("oas-gen", p_rt, "OASRuntime.framework")])

# The tests' descriptions made their clients by oas-gen before the sources
# compile, as oaskit.make does on GNUstep: a script phase, which Xcode runs
# before the Sources phase (a build rule's headers may come too late for
# the sources that import them).
client_phase = add(oid("phase", "OASKitTests", "openapi"), "OpenAPI clients", [
    ("isa", "PBXShellScriptBuildPhase"),
    ("buildActionMask", "2147483647"),
    ("files", []),
    ("inputFileListPaths", []),
    ("inputPaths", ['"$(BUILT_PRODUCTS_DIR)/oas-gen"'] + ['"$(SRCROOT)/Tests/%s"' % c for c in CLIENTS]),
    ("name", '"OpenAPI clients"'),
    ("outputFileListPaths", []),
    ("outputPaths", ['"$(DERIVED_FILE_DIR)/%s.%s"' % (n, e) for n in CLIENT_NAMES for e in ("h", "m")]),
    ("runOnlyForDeploymentPostprocessing", "0"),
    ("shellPath", "/bin/sh"),
    ("shellScript", q("".join('"$BUILT_PRODUCTS_DIR/oas-gen" -prefix "$OPENAPI_PREFIX" -o "$DERIVED_FILE_DIR" '
                              '"$SRCROOT/Tests/%s" || exit 1\n' % c for c in CLIENTS))),
])

# ---------------------------------------------------------------- groups
g_products = group("products", "Products", [p_fw, p_rt, p_tests, p_gen])
g_main = group("main", None, [
    group("runtime", "OASRuntime", [group("rtpublic", "Public", rt_header_refs)] + rt_private_refs + rt_src_refs),
    group("source", "OASKit", [group("public", "Public", header_refs)] + private_refs + src_refs),
    group("libyaml", "libyaml", c_refs),
    group("tools", "Tools", tool_refs),
    group("tests", "Tests", test_support + test_refs + [group("clients", "Clients", client_refs + generated_refs), fixtures]),
    group("configs", "Configs", [cfg_refs[c] for c in CONFIGS]),
    group("frameworks", "Frameworks", [security]),
    g_products,
])


# ---------------------------------------------------------------- settings
def settings(d):
    return "{\n%s\t\t\t}" % "".join("\t\t\t\t%s = %s;\n" % (k, v) for k, v in sorted(d.items()))


def configs(key, debug, release, base=True):
    ids = []
    for cfg, s in (("Debug", debug), ("Release", release)):
        fields = [("isa", "XCBuildConfiguration")]
        if base:
            fields.append(("baseConfigurationReference",
                           "%s /* %s.xcconfig */" % (cfg_refs[cfg + ".xcconfig"], cfg)))
        fields += [("buildSettings", settings(s)), ("name", cfg)]
        ids.append(add(oid("config", key, cfg), cfg, fields))
    return add(oid("configlist", key), 'Build configuration list for %s' % key, [
        ("isa", "XCConfigurationList"),
        ("buildConfigurations", names(ids)),
        ("defaultConfigurationIsVisible", "0"),
        ("defaultConfigurationName", "Release"),
    ])


FRAMEWORK = {
    "DEFINES_MODULE": "YES",
    "DYLIB_COMPATIBILITY_VERSION": "1",
    "DYLIB_CURRENT_VERSION": "1",
    "DYLIB_INSTALL_NAME_BASE": '"@rpath"',
    "GCC_PREPROCESSOR_DEFINITIONS": YAML_DEFINITIONS,
    "HEADER_SEARCH_PATHS": '("$(SRCROOT)/Source/OASRuntime/include", "$(SRCROOT)/Source/OASKit/include", '
                           '"$(SRCROOT)/Source/OASKit/include/OASKit", "$(SRCROOT)/ThirdParty/libyaml/include")',
    "INSTALL_PATH": '"$(LOCAL_LIBRARY_DIR)/Frameworks"',
    "IPHONEOS_DEPLOYMENT_TARGET": "15.0",
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/../Frameworks", "@loader_path/Frameworks")',
    "PRODUCT_BUNDLE_IDENTIFIER": "io.github.ashalkhakov.OASKit",
    "SDKROOT": "auto",
    "SKIP_INSTALL": "YES",
    "SUPPORTED_PLATFORMS": '"macosx iphoneos iphonesimulator"',
    "SUPPORTS_MACCATALYST": "NO",
    "TARGETED_DEVICE_FAMILY": '"1,2"',
}
RUNTIME = dict(FRAMEWORK)
del RUNTIME["GCC_PREPROCESSOR_DEFINITIONS"]
RUNTIME["HEADER_SEARCH_PATHS"] = ('("$(SRCROOT)/Source/OASRuntime/include", "$(SRCROOT)/Source/OASRuntime/include/OASRuntime", '
                                  '"$(SRCROOT)/Source/OASRuntime")')
RUNTIME["PRODUCT_BUNDLE_IDENTIFIER"] = "io.github.ashalkhakov.OASRuntime"
TESTS_SETTINGS = {
    "ENABLE_USER_SCRIPT_SANDBOXING": "NO",
    "HEADER_SEARCH_PATHS": '("$(SRCROOT)/Tests")',
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/../Frameworks", "@loader_path/../Frameworks")',
    "OPENAPI_PREFIX": CLIENT_PREFIX,
    "PRODUCT_BUNDLE_IDENTIFIER": "io.github.ashalkhakov.OASKitTests",
}
TOOL_SETTINGS = {
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path", "@executable_path/../Frameworks")',
    "PRODUCT_NAME": "oas-gen",
}
cl_project = configs("PBXProject \"OASKit\"", {}, {}, base=False)
cl_fw = configs("PBXNativeTarget \"OASKit\"", FRAMEWORK, FRAMEWORK)
cl_rt = configs("PBXNativeTarget \"OASRuntime\"", RUNTIME, RUNTIME)
cl_tests = configs("PBXNativeTarget \"OASKitTests\"", TESTS_SETTINGS, TESTS_SETTINGS)
cl_gen = configs("PBXNativeTarget \"oas-gen\"", TOOL_SETTINGS, TOOL_SETTINGS)


def dependency(target, on_id, on_name):
    proxy = add(oid("proxy", target, on_name), "PBXContainerItemProxy", [
        ("isa", "PBXContainerItemProxy"),
        ("containerPortal", "%s /* Project object */" % project_id),
        ("proxyType", "1"),
        ("remoteGlobalIDString", on_id),
        ("remoteInfo", on_name),
    ])
    return add(oid("dep", target, on_name), "PBXTargetDependency", [
        ("isa", "PBXTargetDependency"),
        ("target", "%s /* %s */" % (on_id, on_name)),
        ("targetProxy", "%s /* PBXContainerItemProxy */" % proxy),
    ])


def target(name, cfglist, phases, deps, prod, ptype, rules=()):
    return add(oid("target", name), name, [
        ("isa", "PBXNativeTarget"),
        ("buildConfigurationList", '%s /* Build configuration list for PBXNativeTarget "%s" */' % (cfglist, name)),
        ("buildPhases", names(phases)),
        ("buildRules", names(rules)),
        ("dependencies", names(deps)),
        ("name", q(name)),
        ("productName", q(name)),
        ("productReference", "%s /* %s */" % (prod, objects[prod][0])),
        ("productType", '"%s"' % ptype),
    ])


t_rt = target("OASRuntime", cl_rt, [rt_headers, rt_sources, rt_frameworks], [], p_rt,
              "com.apple.product-type.framework")
t_fw = target("OASKit", cl_fw, [fw_headers, fw_sources, fw_frameworks], [dependency("OASKit", t_rt, "OASRuntime")], p_fw,
              "com.apple.product-type.framework")
t_gen = target("oas-gen", cl_gen, [gen_sources, gen_frameworks], [dependency("oas-gen", t_fw, "OASKit")], p_gen,
               "com.apple.product-type.tool")
t_tests = target("OASKitTests", cl_tests, [client_phase, t_sources, t_frameworks, t_resources],
                 [dependency("OASKitTests", t_fw, "OASKit"), dependency("OASKitTests", t_gen, "oas-gen")], p_tests,
                 "com.apple.product-type.bundle.unit-test")

add(project_id, "Project object", [
    ("isa", "PBXProject"),
    ("attributes", "{\n\t\t\t\tBuildIndependentTargetsInParallel = 1;\n\t\t\t\tLastUpgradeCheck = 1600;\n\t\t\t}"),
    ("buildConfigurationList", '%s /* Build configuration list for PBXProject "OASKit" */' % cl_project),
    ("compatibilityVersion", '"Xcode 14.0"'),
    ("developmentRegion", "en"),
    ("hasScannedForEncodings", "0"),
    ("knownRegions", ["en", "Base"]),
    ("mainGroup", g_main),
    ("productRefGroup", "%s /* Products */" % g_products),
    ("projectDirPath", '""'),
    ("projectRoot", '""'),
    ("targets", names([t_rt, t_fw, t_gen, t_tests])),
])


# ---------------------------------------------------------------- serialise
def value(v, indent):
    if isinstance(v, list):
        if not v:
            return "(\n%s)" % ("\t" * indent)
        inner = "".join("%s%s,\n" % ("\t" * (indent + 1), x) for x in v)
        return "(\n%s%s)" % (inner, "\t" * indent)
    return v


def render():
    by_isa = {}
    for ident, (comment, fields) in objects.items():
        by_isa.setdefault(dict(fields)["isa"], []).append((ident, comment, fields))
    out = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {", "\t};",
           "\tobjectVersion = 56;", "\tobjects = {", ""]
    for isa in sorted(by_isa):
        out.append("/* Begin %s section */" % isa)
        for ident, comment, fields in sorted(by_isa[isa]):
            head = "\t\t%s%s = {" % (ident, " /* %s */" % comment if comment else "")
            if isa in ("PBXBuildFile", "PBXFileReference"):
                out.append(head + " " + " ".join("%s = %s;" % (k, value(v, 0)) for k, v in fields) + " };")
            else:
                out.append(head)
                for k, v in fields:
                    out.append("\t\t\t%s = %s;" % (k, value(v, 3)))
                out.append("\t\t};")
        out.append("/* End %s section */" % isa)
        out.append("")
    out += ["\t};", "\trootObject = %s /* Project object */;" % project_id, "}", ""]
    return "\n".join(out)


proj = os.path.join(ROOT, "OASKit.xcodeproj")
os.makedirs(os.path.join(proj, "xcshareddata", "xcschemes"), exist_ok=True)
with open(os.path.join(proj, "project.pbxproj"), "w") as f:
    f.write(render())


# ---------------------------------------------------------------- schemes
def ref(tid, name, product_name):
    return ('<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "%s" '
            'BuildableName = "%s" BlueprintName = "%s" '
            'ReferencedContainer = "container:OASKit.xcodeproj"></BuildableReference>'
            % (tid, product_name, name))


def scheme(name, build, test=None):
    entries = "".join(
        '<BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" '
        'buildForArchiving = "YES" buildForAnalyzing = "YES">%s</BuildActionEntry>' % r for r in build)
    testables = ('<TestableReference skipped = "NO">%s</TestableReference>' % test) if test else ""
    xml = ('<?xml version="1.0" encoding="UTF-8"?>\n'
           '<Scheme LastUpgradeVersion = "1600" version = "1.7">'
           '<BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">'
           '<BuildActionEntries>%s</BuildActionEntries></BuildAction>'
           '<TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" '
           'selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">'
           '<Testables>%s</Testables></TestAction>'
           '<LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" '
           'selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" '
           'useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" '
           'debugServiceExtension = "internal" allowLocationSimulation = "YES"></LaunchAction>'
           '<ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" '
           'useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES"></ProfileAction>'
           '<AnalyzeAction buildConfiguration = "Debug"></AnalyzeAction>'
           '<ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"></ArchiveAction>'
           '</Scheme>\n') % (entries, testables)
    with open(os.path.join(proj, "xcshareddata", "xcschemes", name + ".xcscheme"), "w") as f:
        f.write(xml)


rt_ref = ref(t_rt, "OASRuntime", "OASRuntime.framework")
fw_ref = ref(t_fw, "OASKit", "OASKit.framework")
tests_ref = ref(t_tests, "OASKitTests", "OASKitTests.xctest")
gen_ref = ref(t_gen, "oas-gen", "oas-gen")
scheme("OASKit", [rt_ref, fw_ref], test=tests_ref)
scheme("oas-gen", [gen_ref])
print("wrote", proj)
