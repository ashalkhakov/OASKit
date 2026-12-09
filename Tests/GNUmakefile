# OASKit's tests: an XCTest bundle (GNUstep's tools-xctest).
#
#   make -C Tests run-tests
#   # or from the root: make check

ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

BUNDLE_NAME = OASKitTests
OASKitTests_NEEDS_GUI = no
OASKitTests_OBJC_FILES = \
	OASCallingTests.m \
	OASEditorTests.m \
	OASFakeService.m \
	OASGeneratorTests.m \
	OASImportTests.m \
	OASReadingTests.m \
	OASRuntimeTests.m \
	OASTestSupport.m \
	OASValidatorTests.m \
	OASWritingTests.m

OASKitTests_RESOURCE_FILES = Fixtures
OASKitTests_INCLUDE_DIRS = -I../Source/OASRuntime/include -I../Source/OASKit/include -I../Source/OASKit/include/OASKit -I.
OASKitTests_LIB_DIRS = -L../obj
OASKitTests_OBJC_LIBS += -lOASKit -lOASRuntime -lXCTest

ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
OASKitTests_OBJC_LIBS += -ldispatch
endif

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

# Clients/Store.yaml's client (Store.h, Store.m), made by oas-gen as built
# in ../Tools.
OASKitTests_OPENAPI_FILES = Clients/Store.yaml
OASKitTests_OPENAPI_PREFIX = ST
OAS_GEN = LD_LIBRARY_PATH="$(CURDIR)/../obj$${LD_LIBRARY_PATH:+:$$LD_LIBRARY_PATH}" PATH="$(CURDIR)/../obj:$$PATH" \
	../Tools/$(GNUSTEP_OBJ_DIR)/oas-gen
include ../Tools/oaskit.make

XCTEST ?= xctest

.PHONY: run-tests
run-tests: all
	LD_LIBRARY_PATH="$(CURDIR)/../obj$${LD_LIBRARY_PATH:+:$$LD_LIBRARY_PATH}" \
	PATH="$(CURDIR)/../obj:$$PATH" $(XCTEST) "$(BUNDLE_NAME).bundle"

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/bundle.make
-include GNUmakefile.postamble
