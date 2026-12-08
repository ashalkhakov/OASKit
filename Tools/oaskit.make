# oaskit.make: OpenAPI descriptions' clients, made by oas-gen and compiled
# with the target that names them.
#
#     include $(GNUSTEP_MAKEFILES)/common.make
#
#     TOOL_NAME = petshop
#     petshop_OBJC_FILES = main.m
#     petshop_OPENAPI_FILES = Petstore.yaml
#     petshop_OPENAPI_PREFIX = PS
#     petshop_TOOL_LIBS += -lOASRuntime
#
#     include $(GNUSTEP_MAKEFILES)/oaskit.make
#     include $(GNUSTEP_MAKEFILES)/tool.make
#
# Before the target builds, each description (Name.yaml, Name.json: its
# name up to the first dot) is made Name.h and Name.m in
# $(GNUSTEP_OBJ_DIR)/OpenAPIClients/<target>, which is on the target's
# include path (#import "Petstore.h"); a file is rewritten only when its
# text changes. A description oas-gen cannot make in full fails the build.
# Set the variables before including this file, and include it before the
# target's {application,tool,framework,bundle,library}.make.
#
# oas-gen is looked up on PATH; OAS_GEN=... names another.

OAS_GEN ?= oas-gen

_OAS_TARGETS = $(FRAMEWORK_NAME) $(APP_NAME) $(TOOL_NAME) $(BUNDLE_NAME) $(LIBRARY_NAME) $(CTOOL_NAME)

# This file's first rule would become make's default goal: the one in
# effect is restored at the end.
_OAS_SAVED_DEFAULT_GOAL := $(.DEFAULT_GOAL)

define _oas_template
ifneq ($$(strip $$($(1)_OPENAPI_FILES)),)
$(1)_OPENAPI_DIR = $$(GNUSTEP_OBJ_DIR)/OpenAPIClients/$(1)
$(1)_OBJC_FILES += $$(foreach file,$$($(1)_OPENAPI_FILES),$$($(1)_OPENAPI_DIR)/$$(firstword $$(subst ., ,$$(notdir $$(file)))).m)
$(1)_INCLUDE_DIRS += -I$$($(1)_OPENAPI_DIR)
_OAS_RULES += _oas-gen-$(1)

.PHONY: _oas-gen-$(1)
_oas-gen-$(1):
	@for description in $$($(1)_OPENAPI_FILES); do \
	  $$(OAS_GEN) -prefix '$$($(1)_OPENAPI_PREFIX)' -o '$$($(1)_OPENAPI_DIR)' "$$$$description" || exit 1; \
	done
endif
endef

$(foreach _oas_target,$(_OAS_TARGETS),$(eval $(call _oas_template,$(_oas_target))))

before-all:: $(_OAS_RULES)

after-clean::
	rm -rf $(GNUSTEP_OBJ_DIR)/OpenAPIClients

ifeq ($(_OAS_SAVED_DEFAULT_GOAL),)
.DEFAULT_GOAL := all
else
.DEFAULT_GOAL := $(_OAS_SAVED_DEFAULT_GOAL)
endif
