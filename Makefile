# YouTubeRevive – ARMv6 / iOS 3.x YouTube revival
TARGET := iphone:clang:latest:3.1
ARCHS  := armv6 armv7

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = YouTubeRevive

YouTubeRevive_FILES = Tweak.x
YouTubeRevive_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function
YouTubeRevive_FRAMEWORKS = UIKit Foundation
YouTubeRevive_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 YouTube 2>/dev/null || true"
