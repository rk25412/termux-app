LOCAL_PATH:= $(call my-dir)
include $(CLEAR_VARS)
LOCAL_MODULE := libtermux-bootstrap
LOCAL_SRC_FILES := termux-bootstrap-zip.S termux-bootstrap.c
include $(BUILD_SHARED_LIBRARY)

# The zip is included with ".incbin", which ndk-build does not track. Without this,
# the APK would keep an old bootstrap after a new one has been downloaded.
$(LOCAL_PATH)/termux-bootstrap-zip.S: $(wildcard $(LOCAL_PATH)/bootstrap-*.zip)
