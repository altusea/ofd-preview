# OFD Quick Look & Conversion Tools
# ==================================

PLUGIN_NAME  = OFDQuickLook.qlgenerator
BUILD_DIR    = .build
RELEASE_DIR  = $(BUILD_DIR)/apple/Products/Release
SWIFT_BUILD  = swift build -c release --arch arm64 --arch x86_64

INSTALL_DIR_USER   = $(HOME)/Library/QuickLook
INSTALL_DIR_SYSTEM = /Library/QuickLook
INSTALL_BIN_DIR    = /usr/local/bin

.PHONY: all build cli bundle sign install install-user install-system test clean

all: build cli

# Build everything
build:
	@echo "🔨 Building..."
	@$(SWIFT_BUILD)
	@echo "  ✅ Build complete"

# Build and install CLI tool
cli: build
	@echo "🔧 Installing ofd2png CLI tool..."
	@BIN=$$(find $(RELEASE_DIR) -name "ofd2png" -type f 2>/dev/null | head -1); \
	if [ -z "$$BIN" ]; then \
		BIN=$$(find $(BUILD_DIR) -name "ofd2png" -type f 2>/dev/null | head -1); \
	fi; \
	if [ -n "$$BIN" ]; then \
		sudo cp "$$BIN" $(INSTALL_BIN_DIR)/ofd2png; \
		echo "  ✅ Installed to $(INSTALL_BIN_DIR)/ofd2png"; \
	else \
		echo "  ❌ Binary not found"; \
	fi

# Create Quick Look generator bundle (legacy, may not work on macOS 14+)
bundle: build
	@echo "📦 Creating $(PLUGIN_NAME)..."
	@rm -rf $(PLUGIN_NAME)
	@mkdir -p $(PLUGIN_NAME)/Contents/MacOS
	@cp Info.plist $(PLUGIN_NAME)/Contents/
	@DYLIB=$$(find $(RELEASE_DIR) -name "libOFDQuickLook.dylib" 2>/dev/null | head -1); \
	if [ -z "$$DYLIB" ]; then \
		DYLIB=$$(find $(BUILD_DIR) -name "libOFDQuickLook.dylib" 2>/dev/null | head -1); \
	fi; \
	if [ -z "$$DYLIB" ]; then \
		echo "❌ Could not find libOFDQuickLook.dylib"; exit 1; \
	fi; \
	cp "$$DYLIB" $(PLUGIN_NAME)/Contents/MacOS/OFDQuickLook; \
	chmod +x $(PLUGIN_NAME)/Contents/MacOS/OFDQuickLook
	@echo "  ✅ Bundle created at $(PLUGIN_NAME)"

# Sign bundle
sign: bundle
	@echo "🔐 Signing..."
	@codesign --force --sign - $(PLUGIN_NAME) 2>/dev/null
	@echo "  ✅ Signed"

# Install Quick Look plugin (may only work on macOS 12-13)
install-user: sign
	@echo "🔧 Installing Quick Look plugin (legacy)..."
	@mkdir -p $(INSTALL_DIR_USER)
	@rm -rf $(INSTALL_DIR_USER)/$(PLUGIN_NAME)
	@cp -R $(PLUGIN_NAME) $(INSTALL_DIR_USER)/
	@qlmanage -r > /dev/null 2>&1 || true
	@echo "  ✅ Installed to $(INSTALL_DIR_USER)/$(PLUGIN_NAME)"
	@echo "  ⚠️  Note: .qlgenerator plugins may not work on macOS 14+"

install-system: sign
	@echo "🔧 Installing system-wide (requires sudo)..."
	@sudo mkdir -p $(INSTALL_DIR_SYSTEM)
	@sudo rm -rf $(INSTALL_DIR_SYSTEM)/$(PLUGIN_NAME)
	@sudo cp -R $(PLUGIN_NAME) $(INSTALL_DIR_SYSTEM)/
	@qlmanage -r > /dev/null 2>&1 || true
	@echo "  ✅ Installed to $(INSTALL_DIR_SYSTEM)/$(PLUGIN_NAME)"

install: install-user

# Test
test:
	@echo "🧪 Testing CLI tool..."
	@if command -v ofd2png &> /dev/null; then \
		echo "  ofd2png /tmp/test-invoice.ofd /tmp/test.png"; \
		ofd2png /tmp/test-invoice.ofd /tmp/test.png 2>&1; \
	else \
		swift run ofd2png /tmp/test-invoice.ofd /tmp/test.png 2>&1; \
	fi
	@echo ""
	@echo "To test Quick Look (legacy):"
	@echo "  qlmanage -p /path/to/file.ofd"

clean:
	@rm -rf $(PLUGIN_NAME)
	@swift package clean 2>/dev/null || true
	@echo "🧹 Cleaned"
