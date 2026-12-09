# OASKit on GNUstep (Linux, Windows): make, make check, make install.
# Requires clang + libobjc2 (the modern runtime); GCC's libobjc will not do.
#
#   . /usr/share/GNUstep/Makefiles/GNUstep.sh
#   make
#   make check
#   make install
#
# Apple's platforms: Makefile.apple.

ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

ifeq ($(findstring gcc,$(CC)),gcc)
$(error OASKit requires clang + libobjc2. GCC's libobjc is the old fragile runtime.)
endif

OAS_INCLUDE_DIRS = -ISource/OASRuntime/include -ISource/OASKit/include -ISource/OASKit/include/OASKit -IThirdParty/libyaml/include
OAS_OBJCFLAGS = -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

# OASRuntime: what generated clients link; OASKit: the description, on it.
LIBRARY_NAME = OASRuntime OASKit

# Windows: a DLL exports what it marks; each library's constants are marked
# by OASRUNTIME_EXPORT (OASRuntimeDefines.h) and OASKIT_EXPORT (OASDefines.h).
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
OASRuntime_CPPFLAGS += "-DOASRUNTIME_EXPORT=__declspec(dllexport) extern"
OASKit_CPPFLAGS += "-DOASKIT_EXPORT=__declspec(dllexport) extern"
OASRuntime_LIBRARIES_DEPEND_UPON += -lws2_32
endif

# OASRuntime's system (Source/OASRuntime/gnustep): GnuTLS and libcurl.
OASRuntime_NEEDS_GUI = no
OASRuntime_OBJC_FILES = \
	Source/OASRuntime/OASAuthScheme.m \
	Source/OASRuntime/OASClient.m \
	Source/OASRuntime/OASCredential.m \
	Source/OASRuntime/OASJSONValues.m \
	Source/OASRuntime/OASLoopbackListener.m \
	Source/OASRuntime/OASOAuth2Credential.m \
	Source/OASRuntime/OASParameterStyle.m \
	Source/OASRuntime/OASRequest.m \
	Source/OASRuntime/OASRuntimeSupport.m \
	Source/OASRuntime/OASSignedCredentials.m \
	Source/OASRuntime/OASTransport.m \
	Source/OASRuntime/gnustep/OASSystem.m

OASRuntime_HEADER_FILES = \
	OASAuthScheme.h \
	OASClient.h \
	OASCredential.h \
	OASJSONValues.h \
	OASParameterStyle.h \
	OASRequest.h \
	OASRuntime.h \
	OASRuntimeDefines.h \
	OASSecretStore.h \
	OASTransport.h

OASRuntime_HEADER_FILES_DIR = Source/OASRuntime/include/OASRuntime
OASRuntime_HEADER_FILES_INSTALL_DIR = OASRuntime
OASRuntime_INCLUDE_DIRS = -ISource/OASRuntime/include -ISource/OASRuntime/include/OASRuntime -ISource/OASRuntime
OASRuntime_OBJCFLAGS += $(OAS_OBJCFLAGS)
OASRuntime_LIBRARIES_DEPEND_UPON += -lgnutls -lcurl -ldispatch $(FND_LIBS) $(OBJC_LIBS)

OASKit_NEEDS_GUI = no
OASKit_OBJC_FILES = \
	Source/OASKit/OASCalling.m \
	Source/OASKit/OASCollection.m \
	Source/OASKit/OASCollectionReaders.m \
	Source/OASKit/OASDescribing.m \
	Source/OASKit/OASDocument.m \
	Source/OASKit/OASEditor.m \
	Source/OASKit/OASGenerator.m \
	Source/OASKit/OASJSONParser.m \
	Source/OASKit/OASJournal.m \
	Source/OASKit/OASMap.m \
	Source/OASKit/OASModel.m \
	Source/OASKit/OASNode.m \
	Source/OASKit/OASObject.m \
	Source/OASKit/OASPostmanWriter.m \
	Source/OASKit/OASReader.m \
	Source/OASKit/OASRequestFile.m \
	Source/OASKit/OASValidator.m \
	Source/OASKit/OASWriter.m \
	Source/OASKit/OASYAMLParser.m

# libyaml (ThirdParty/libyaml, MIT): read YAML with, built into the library,
# its symbols not exported.
OASKit_C_FILES = \
	ThirdParty/libyaml/src/api.c \
	ThirdParty/libyaml/src/dumper.c \
	ThirdParty/libyaml/src/emitter.c \
	ThirdParty/libyaml/src/loader.c \
	ThirdParty/libyaml/src/parser.c \
	ThirdParty/libyaml/src/reader.c \
	ThirdParty/libyaml/src/scanner.c \
	ThirdParty/libyaml/src/writer.c

OASKit_HEADER_FILES = \
	OASCalling.h \
	OASDefines.h \
	OASDocument.h \
	OASEditor.h \
	OASGenerator.h \
	OASImport.h \
	OASJournal.h \
	OASKit.h \
	OASMap.h \
	OASModel.h \
	OASObject.h \
	OASProblem.h \
	OASRequestFile.h \
	OASValidator.h

OASKit_HEADER_FILES_DIR = Source/OASKit/include/OASKit
OASKit_HEADER_FILES_INSTALL_DIR = OASKit
OASKit_INCLUDE_DIRS = $(OAS_INCLUDE_DIRS)
OASKit_OBJCFLAGS += $(OAS_OBJCFLAGS)
OASKit_LIB_DIRS = -L./$(GNUSTEP_OBJ_DIR)
OASKit_LIBRARIES_DEPEND_UPON += -lOASRuntime $(FND_LIBS) $(OBJC_LIBS)
OASKit_CFLAGS += -fvisibility=hidden -DYAML_DECLARE_STATIC -DYAML_VERSION_MAJOR=0 -DYAML_VERSION_MINOR=2 \
	-DYAML_VERSION_PATCH=5 '-DYAML_VERSION_STRING="0.2.5"' -Wno-unused-value

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/library.make
-include GNUmakefile.postamble

# UDCode's API Workbench extension (UDCodeExtension/, docs/UDCODE.md), where
# UDCode's SDK is installed (.github/pins.env's UDCODEKIT_VERSION): built,
# not installed; Scripts/udcx.sh packages it.
OAS_UDCODE = $(if $(wildcard $(GNUSTEP_LOCAL_HEADERS)/UDCodeKit/UDExtension.h $(GNUSTEP_SYSTEM_HEADERS)/UDCodeKit/UDExtension.h),UDCodeExtension)

# oas-gen and oaskit.make (Tools/), on the libraries; the extension.
after-all::
	$(MAKE) -C Tools
	$(if $(OAS_UDCODE),$(MAKE) -C UDCodeExtension)

after-install::
	$(MAKE) -C Tools install

after-uninstall::
	$(MAKE) -C Tools uninstall

# make check: the tests (Tests/), an XCTest bundle, against the libraries
# and oas-gen as built here; the extension's (UDCodeExtension/Tests), where
# it is built.
check::
	$(MAKE) -C Tests run-tests
	$(if $(OAS_UDCODE),$(MAKE) -C UDCodeExtension/Tests run-tests)

after-clean::
	$(MAKE) -C Tools clean
	$(MAKE) -C Tests clean
	$(if $(OAS_UDCODE),$(MAKE) -C UDCodeExtension clean)
	$(if $(OAS_UDCODE),$(MAKE) -C UDCodeExtension/Tests clean)
