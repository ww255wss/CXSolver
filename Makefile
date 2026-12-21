export THEOS_PACKAGE_SCHEME = roothide
ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = ChaoXingStudy

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CXSolver
CXSolver_FILES = Tweak.xm CXStealth.xm CXSolver.m CXQuestionParser.m CXAnswerClient.m CXOverlayWindow.m
CXSolver_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
CXSolver_FRAMEWORKS = UIKit Foundation Vision CoreGraphics
CXSolver_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 ChaoXingStudy"
