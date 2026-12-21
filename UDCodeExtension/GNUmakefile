# UDCode's API Workbench extension (docs/UDCODE.md): OpenAPI.bundle, OpenAPI
# descriptions and their services in UDCode. Built against UDCode's SDK (its
# udcodekit archive, .github/pins.env's UDCODEKIT_VERSION) installed on the
# same GNUstep stack as UDCode's; the top GNUmakefile builds it only where
# that SDK is. Scripts/udcx.sh packages it, its libraries inside it.
ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

BUNDLE_NAME = OpenAPI
BUNDLE_EXTENSION = .bundle
OpenAPI_PRINCIPAL_CLASS = OASUExtension
OpenAPI_NEEDS_GUI = yes
OpenAPI_STANDARD_INSTALL = no

OpenAPI_OBJC_FILES = \
	OASUBottomViewController.m \
	OASUBuilderViewController.m \
	OASUCredentialFieldRow.m \
	OASUCredentialSheet.m \
	OASUDocument.m \
	OASUEditorViewController.m \
	OASUExtension.m \
	OASUInspectorViewController.m \
	OASUNavigatorViewController.m \
	OASUImportSheet.m \
	OASUNewRequestSheet.m \
	OASUServiceSheet.m \
	OASUServices.m
OpenAPI_RESOURCE_FILES = \
	Resources/LanguageInfo.plist \
	OASUBottom.xib \
	OASUBuilder.xib \
	OASUCredentialField.xib \
	OASUCredentialSheet.xib \
	OASUEditor.xib \
	OASUInspector.xib \
	OASUNavigator.xib \
	OASUImportSheet.xib \
	OASUNewRequestSheet.xib \
	OASUServiceSheet.xib

OpenAPI_INCLUDE_DIRS = -I. -I../Source/OASRuntime/include -I../Source/OASKit/include
OpenAPI_LIB_DIRS = -L../obj
# Its own libraries, which the package puts beside its binary: found from
# where the binary is. UDCode's own (UDCodeKit, GNUstep's) are the running
# UDCode's: on Linux left for it, as UDCode's own plug-ins leave them; a
# Windows DLL is linked against all it uses.
OpenAPI_BUNDLE_LIBS += -lOASKit -lOASRuntime -ldispatch
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
OpenAPI_BUNDLE_LIBS += -lUDCodeKit -lUDPieceTable -lLSPKit -lgnustep-gui -lgnustep-base -lobjc
else
OpenAPI_LDFLAGS += -Wl,-rpath,'$$ORIGIN'
endif

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

include $(GNUSTEP_MAKEFILES)/bundle.make
