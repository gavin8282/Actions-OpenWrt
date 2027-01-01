#
# Copyright (C) 2021 ImmortalWrt
# <https://immortalwrt.org>
#
# This is free software, licensed under the GNU General Public License v3.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=vlmcsd
# apk (OpenWrt 25.12 default package format) rejects versions that do not start
# with a digit: "svn1113-r3" fails with "package version is invalid".
# Use the numeric SVN revision as PKG_VERSION and keep the upstream tarball
# name / internal top-level directory (vlmcsd-svn1113) explicit below.
PKG_VERSION:=1113
PKG_RELEASE:=3

PKG_SOURCE:=vlmcsd-svn1113.tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/Wind4/vlmcsd/tar.gz/svn1113?
PKG_HASH:=62f55c48f5de1249c2348ab6b96dabbe7e38899230954b0c8774efb01d9c42cc

# Unpacking extracts into $(PKG_BUILD_DIR)/.., so the tarball's top-level
# directory (vlmcsd-svn1113) must match PKG_BUILD_DIR; it can no longer be
# derived from PKG_NAME-PKG_VERSION.
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-svn1113

PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=fuyumi <280604399@qq.com>

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk

define Package/vlmcsd
	SECTION:=net
	CATEGORY:=Network
	TITLE:=A KMS Emulator in C
	URL:=https://github.com/Wind4/vlmcsd
	DEPENDS:=+libpthread
endef

define Package/vlmcsd/description
	KMS Emulator in C (currently runs on Linux including Android, FreeBSD,
	Solaris, Minix, Mac OS, iOS, Windows with or without Cygwin)
endef

define Package/vlmcsd/install
	$(INSTALL_DIR) $(1)/usr/bin
	#$(INSTALL_BIN) $(PKG_BUILD_DIR)/bin/vlmcs $(1)/usr/bin/vlmcs
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/bin/vlmcsd $(1)/usr/bin/vlmcsd

	$(INSTALL_DIR) $(1)/etc
	$(INSTALL_CONF) ./files/vlmcsd.ini $(1)/etc/vlmcsd.ini
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/vlmcsd.init $(1)/etc/init.d/vlmcsd
endef

define Package/vlmcsd/conffiles
/etc/vlmcsd.ini
endef

# vlmcsd's src/GNUmakefile builds BASECFLAGS with
#   -DVLMCSD_COMPILER=\"$(notdir $(CC))\"
# which breaks when CC has two words (ccache-wrapped TARGET_CC): the escaped
# quotes are passed literally to the shell, splitting the define into two
# arguments and making gcc see a second input file
# ("cannot specify '-o' with '-c' ... with multiple files").
# Use the single-word TARGET_CC_NOCACHE, as immortalwrt's package does.
MAKE_FLAGS += \
	CC="$(TARGET_CC_NOCACHE)" \
	VLMCSD_VERSION="svn1113"

$(eval $(call BuildPackage,vlmcsd))
