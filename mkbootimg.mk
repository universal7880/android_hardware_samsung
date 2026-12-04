# SPDX-License-Identifier: Apache-2.0

# Samsung's legacy bootloader expects a DTBH payload in the v0 boot image.
samsung_dtbh_tool := $(HOST_OUT_EXECUTABLES)/$(TARGET_CUSTOM_DTBTOOL)$(HOST_EXECUTABLE_SUFFIX)
samsung_bootimg_packer := $(HOST_OUT_EXECUTABLES)/samsung_pack_dtbh_bootimg$(HOST_EXECUTABLE_SUFFIX)
samsung_dtbh_image := $(PRODUCT_OUT)/dt.img
samsung_dtb_dirs = $(addprefix $(KERNEL_OUT)/arch/$(KERNEL_ARCH)/boot/,dts/exynos dts .)

$(samsung_dtbh_image): $(samsung_dtbh_tool) $(INSTALLED_KERNEL_TARGET)
	$(call pretty,"Target Samsung DTBH image: $@")
	$(hide) set -e; for dir in $(samsung_dtb_dirs); do \
	    if [ -d "$$dir" ]; then dtb_dir="$$dir"; break; fi; \
	done; \
	test -n "$$dtb_dir"; \
	$(samsung_dtbh_tool) $(BOARD_DTBTOOL_ARGS) -o $@ -s $(BOARD_KERNEL_PAGESIZE) "$$dtb_dir"

.PHONY: dtimage
dtimage: $(samsung_dtbh_image)

# mkbootimg writes the base header; the Samsung packer adds the legacy DTBH.
define samsung-pack-boot-image
$(hide) $(MKBOOTIMG) $(filter-out --dt $(samsung_dtbh_image),$(1)) $(INTERNAL_MKBOOTIMG_VERSION_ARGS) $(BOARD_MKBOOTIMG_ARGS) --output $@.base
$(hide) $(samsung_bootimg_packer) $@.base $(samsung_dtbh_image)
$(hide) $(call assert-max-image-size,$@.base,$(2))
$(hide) mv -f $@.base $@
endef

ifneq ($(strip $(INSTALLED_BOOTIMAGE_TARGET)),)
$(INSTALLED_BOOTIMAGE_TARGET): $(MKBOOTIMG) $(INTERNAL_BOOTIMAGE_FILES) $(INSTALLED_KERNEL_TARGET) $(samsung_dtbh_image) $(samsung_bootimg_packer)
	$(call pretty,"Target Samsung boot image: $@")
	$(call samsung-pack-boot-image,--kernel $(call bootimage-to-kernel,$@) $(INTERNAL_BOOTIMAGE_ARGS),$(BOARD_BOOTIMAGE_PARTITION_SIZE))
endif

ifneq ($(strip $(INSTALLED_RECOVERYIMAGE_TARGET)),)
$(INSTALLED_RECOVERYIMAGE_TARGET): $(recoveryimage-deps) $(samsung_dtbh_image) $(samsung_bootimg_packer)
	$(call pretty,"Target Samsung recovery image: $@")
	$(call samsung-pack-boot-image,$(INTERNAL_RECOVERYIMAGE_ARGS),$(BOARD_RECOVERYIMAGE_PARTITION_SIZE))
endif
