MONITCH_CONFIGURATION ?= Debug

.PHONY: lint test generate build dev probe package docs-assets clean check
lint:
	xcrun swift-format lint --strict --recursive Package.swift Sources App Tests
	bash scripts/check-tracked-artifacts.sh
test:
	swift test
generate:
	xcodegen generate
build: generate
	@mkdir -p build
	@xcodebuild -project Monitch.xcodeproj -scheme Monitch -configuration $(MONITCH_CONFIGURATION) -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build >build/build.log 2>&1 || { result=$$?; tail -n 80 build/build.log; exit $$result; }
	codesign --force --sign - build/DerivedData/Build/Products/$(MONITCH_CONFIGURATION)/Monitch.app
	@echo "App: $$(pwd)/build/DerivedData/Build/Products/$(MONITCH_CONFIGURATION)/Monitch.app"
dev: build
	open build/DerivedData/Build/Products/$(MONITCH_CONFIGURATION)/Monitch.app
probe:
	swift run MonitchProbe list
package: build
	mkdir -p dist
	ditto -c -k --sequesterRsrc --keepParent build/DerivedData/Build/Products/$(MONITCH_CONFIGURATION)/Monitch.app dist/Monitch.zip
docs-assets:
	mkdir -p docs/assets
	cp App/Resources/Assets.xcassets/AppIcon.appiconset/icon_512.png docs/assets/monitch-icon.png
	swift scripts/generate-readme-animation.swift docs/assets/monitch-preview.gif
check: lint test build
clean:
	rm -rf build dist .build
