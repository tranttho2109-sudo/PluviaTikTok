ARCHS = armv7
TARGET = iphone:clang:10.3:6.0
THEOS_PACKAGE_COMPRESS = gzip
_THEOS_PLATFORM_DPKG_DEB_COMPRESSION = gzip

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = TokClassic6
TokClassic6_FILES = main.m TC6Net.m TC6Model.m TC6UIStyle.m TC6FeedViewController.m TC6AppDelegate.m
TokClassic6_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore AVFoundation CoreMedia MediaPlayer AudioToolbox Security
TokClassic6_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -Ivendor/include
TokClassic6_LDFLAGS = -Lvendor/lib -lmbedtls -lmbedx509 -lmbedcrypto -lwebp -lz
TokClassic6_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
