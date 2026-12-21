# The API Workbench extension's tests (an XCTest bundle; tools-xctest),
# against UDCode's SDK installed: the extension's sources compiled in (their
# XIBs in this bundle, as in OpenAPI.bundle), UDCodeKit's document and
# project linked.
#
#   make            build the bundle
#   make run-tests  build and run it (under xvfb-run where there is no display)
ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

BUNDLE_NAME = OpenAPITests
OpenAPITests_STANDARD_INSTALL = no

OpenAPITests_OBJC_FILES = \
	OASUTests.m \
	../OASUBottomViewController.m \
	../OASUBuilderViewController.m \
	../OASUCredentialFieldRow.m \
	../OASUCredentialSheet.m \
	../OASUDocument.m \
	../OASUEditorViewController.m \
	../OASUExtension.m \
	../OASUInspectorViewController.m \
	../OASUNavigatorViewController.m \
	../OASUImportSheet.m \
	../OASUNewRequestSheet.m \
	../OASUServiceSheet.m \
	../OASUServices.m \
	../../Tests/OASFakeService.m
OpenAPITests_RESOURCE_FILES = \
	../OASUBottom.xib \
	../OASUBuilder.xib \
	../OASUCredentialField.xib \
	../OASUCredentialSheet.xib \
	../OASUEditor.xib \
	../OASUInspector.xib \
	../OASUNavigator.xib \
	../OASUImportSheet.xib \
	../OASUNewRequestSheet.xib \
	../Resources/LanguageInfo.plist \
	../OASUServiceSheet.xib \
	../../Tests/Fixtures/petstore.yaml

OpenAPITests_INCLUDE_DIRS = -I.. -I../../Tests -I../../Source/OASRuntime/include -I../../Source/OASKit/include
OpenAPITests_LIB_DIRS = -L../../obj
OpenAPITests_BUNDLE_LIBS += -lOASKit -lOASRuntime -lUDCodeKit -lUDPieceTable -lLSPKit -lXCTest -ldispatch
OpenAPITests_NEEDS_GUI = yes

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

include $(GNUSTEP_MAKEFILES)/bundle.make

XCTEST ?= xctest
TEST_TIMEOUT ?= 600
XVFB = $(if $(DISPLAY),,$(shell command -v xvfb-run >/dev/null 2>&1 && echo xvfb-run -a))

.PHONY: run-tests
run-tests: all
	LD_LIBRARY_PATH="$(CURDIR)/../../obj:$$LD_LIBRARY_PATH" PATH="$(CURDIR)/../../obj:$$PATH" \
	  timeout -s ABRT $(TEST_TIMEOUT) $(XVFB) $(XCTEST) $(BUNDLE_NAME).bundle
