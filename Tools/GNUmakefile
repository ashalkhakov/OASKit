# oas-gen, on the libraries at the repository root (built there first; the
# root GNUmakefile builds and installs this after them), and oaskit.make,
# the rule that runs it in a gnustep-make project, installed beside
# gnustep-make's own.
ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

TOOL_NAME = oas-gen
oas-gen_OBJC_FILES = oas-gen.m
oas-gen_INCLUDE_DIRS = -I../Source/OASRuntime/include -I../Source/OASKit/include
oas-gen_LIB_DIRS = -L../obj
oas-gen_TOOL_LIBS = -lOASKit -lOASRuntime

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/tool.make
-include GNUmakefile.postamble

after-install::
	$(MKINSTALLDIRS) $(DESTDIR)$(GNUSTEP_MAKEFILES)
	$(INSTALL_DATA) oaskit.make $(DESTDIR)$(GNUSTEP_MAKEFILES)/oaskit.make

after-uninstall::
	rm -f $(DESTDIR)$(GNUSTEP_MAKEFILES)/oaskit.make
