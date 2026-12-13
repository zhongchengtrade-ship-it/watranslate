export THEOS ?= $(HOME)/theos
export ARCHS = arm64 arm64e
export TARGET = iphone:clang:16.5:15.0
export FINALPACKAGE = 1
export DEBUG = 0
export ADDITIONAL_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = WATranslate
WATranslate_FILES = WATranslate.xm
WATranslate_FRAMEWORKS = UIKit Foundation

include $(THEOS_MAKE_PATH)/library.mk

# 把产物收拢到 dist/，方便下载
after-all::
	@mkdir -p dist
	@cp -f $(THEOS_OBJ_DIR)/WATranslate.dylib dist/ 2>/dev/null || \
	 find .theos -name 'WATranslate.dylib' -exec cp -f {} dist/ \; 2>/dev/null || true
	@cd dist && ldid -S WATranslate.dylib 2>/dev/null || \
	 $${THEOS}/toolchain/linux/iphone/bin/ldid -S WATranslate.dylib 2>/dev/null || true
	@ls -la dist/ || true
