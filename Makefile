ARCHS = arm64
TARGET = iphone:clang:latest:15.0
include $(THEOS)/makefiles/common.mk
LIBRARY_NAME = DNFProbe
DNFProbe_FILES = DNFProbe.c
DNFProbe_CFLAGS = -std=gnu11 -O2 -fno-builtin -fno-stack-protector -Wall -Wextra -Wno-unused-function -Wno-unused-variable -Wno-unused-parameter -Wno-error=pointer-bool-conversion
DNFProbe_LDFLAGS = -Wl,-headerpad_max_install_names -Wl,-undefined,dynamic_lookup -Wl,-not_for_dyld_shared_cache
include $(THEOS_MAKE_PATH)/library.mk
