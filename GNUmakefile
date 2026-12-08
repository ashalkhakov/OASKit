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

OAS_INCLUDE_DIRS = -ISource/OASKit/include -ISource/OASKit/include/OASKit -IThirdParty/libyaml/include
OAS_OBJCFLAGS = -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

LIBRARY_NAME = OASKit

# Windows: a DLL exports what it marks; the library's constants are marked
# by OASKIT_EXPORT (OASDefines.h).
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
OASKit_CPPFLAGS += "-DOASKIT_EXPORT=__declspec(dllexport) extern"
endif

OASKit_NEEDS_GUI = no
OASKit_OBJC_FILES = \
	Source/OASKit/OASDocument.m \
	Source/OASKit/OASEditor.m \
	Source/OASKit/OASJSONParser.m \
	Source/OASKit/OASJournal.m \
	Source/OASKit/OASMap.m \
	Source/OASKit/OASModel.m \
	Source/OASKit/OASNode.m \
	Source/OASKit/OASObject.m \
	Source/OASKit/OASReader.m \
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
	OASDefines.h \
	OASDocument.h \
	OASEditor.h \
	OASJournal.h \
	OASKit.h \
	OASMap.h \
	OASModel.h \
	OASObject.h \
	OASProblem.h \
	OASValidator.h

OASKit_HEADER_FILES_DIR = Source/OASKit/include/OASKit
OASKit_HEADER_FILES_INSTALL_DIR = OASKit
OASKit_INCLUDE_DIRS = $(OAS_INCLUDE_DIRS)
OASKit_OBJCFLAGS += $(OAS_OBJCFLAGS)
OASKit_CFLAGS += -fvisibility=hidden -DYAML_DECLARE_STATIC -DYAML_VERSION_MAJOR=0 -DYAML_VERSION_MINOR=2 \
	-DYAML_VERSION_PATCH=5 '-DYAML_VERSION_STRING="0.2.5"' -Wno-unused-value

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/library.make
-include GNUmakefile.postamble

# make check: the tests (Tests/), an XCTest bundle, against the library as
# built here.
check::
	$(MAKE) -C Tests run-tests

after-clean::
	$(MAKE) -C Tests clean
