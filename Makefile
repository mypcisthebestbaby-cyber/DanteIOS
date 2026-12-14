TARGET := iphone:clang:latest:14.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = ShadowTrackerExtra

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DanteIOS

DanteIOS_FILES = Tweak.xm $(wildcard src/*.mm) $(wildcard src/*.cpp)
DanteIOS_CFLAGS = -fobjc-arc -std=c++17 -O2 \
	-Wno-deprecated-declarations -Wno-unused-function -Wno-unused-variable -Wno-unused-parameter
DanteIOS_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics
DanteIOS_LIBRARIES = substrate z
DanteIOS_LDFLAGS = -lz

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 ShadowTrackerExtra || true"
