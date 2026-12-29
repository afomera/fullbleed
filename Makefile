PINNED_BLOOD := $(HOME)/.blood/toolchains/v0.0.26/blood
BLOOD ?= $(if $(wildcard $(PINNED_BLOOD)),$(PINNED_BLOOD),blood)
RELEASE_FLAGS := --release --opt z
APP_FLAGS := $(RELEASE_FLAGS) --lto full
APP ?= FullBleed.app
GRAMMAR := blood/generated/syntax/rules.h
SYNTAX_TEST := .build/libfullbleed_syntax.dylib
RES = $(APP)/Contents/Resources
APP_RESOURCES := .build/icon-output/Assets.car icons/languages.json .build/ThirdParty.txt
INTEL_APP := .build/intel/FullBleed.app
INTEL_BINS := .build/fullbleed-intel .build/fullbleed-dist-intel .build/fullbleed-test-intel
.PHONY: build build-dist build-intel build-dist-intel run test smoke smoke-intel finder-test
# Keep separate binaries so switching profiles never reuses the wrong diagnostics.
build: .build/fullbleed $(APP_RESOURCES)
build-dist: APP := .build/distribution/FullBleed.app
build-dist: .build/fullbleed-dist $(APP_RESOURCES)
build-intel: APP := $(INTEL_APP)
build-intel: .build/fullbleed-intel $(APP_RESOURCES)
build-dist-intel: APP := .build/distribution-intel/FullBleed.app
build-dist-intel: .build/fullbleed-dist-intel $(APP_RESOURCES)

build build-dist build-intel build-dist-intel:
	$(if $(filter $(INTEL_BINS),$<),@test "$$(lipo -archs $<)" = x86_64)
	mkdir -p $(APP)/Contents/MacOS $(RES)
	$(RM) $(RES)/Languages.deflate $(RES)/Welcome.md
	cp Info.plist $(APP)/Contents/
	cp $< $(APP)/Contents/MacOS/FullBleed.new
	mv $(APP)/Contents/MacOS/FullBleed.new $(APP)/Contents/MacOS/FullBleed
	python3 extras/pack.py
	cp .build/Licenses.zip .build/Languages.xz .build/Themes.xz .build/icon-output/Assets.car themes/*.json $(RES)/
	ln -sfn ../MacOS/FullBleed $(RES)/fullbleed
	codesign --force --sign - $(APP)
	codesign --verify --strict $(APP)

.build/fullbleed-dist .build/fullbleed-dist-intel: override APP_FLAGS += --strip-blame
$(INTEL_BINS): override APP_FLAGS += --target x86_64-apple-darwin
$(INTEL_BINS): BUILD_ENV := BLOOD_CPU=generic
MAC_BINS := .build/fullbleed .build/fullbleed-dist .build/fullbleed-test $(INTEL_BINS)
# Separate generated workspaces keep parallel architecture and test builds independent.
.build/fullbleed-test .build/fullbleed-test-intel: tests/*.m tests/settingsprobe.blood
$(MAC_BINS): blood/*.blood blood/package.lock blood/*.m mac/stage.sh mac/frame.patch Makefile $(GRAMMAR)
	BLOOD="$(BLOOD)" sh mac/stage.sh .build/mac-$(@F)
	cd .build/mac-$(@F) && $(BUILD_ENV) $(BLOOD) build fullbleed.main $(APP_FLAGS) -o ../$(@F)

.build/icon-output/Assets.car: fullbleed-icon.png icons/icon.json icon.py
	python3 icon.py

.build/deps: extras/Cargo.toml extras/Cargo.lock
	mkdir -p .build
	cargo fetch --locked --manifest-path extras/Cargo.toml
	touch $@

$(GRAMMAR): syntax/*.blood syntax/convert/*.blood syntax/package.lock syntax/*.c syntax/*.py blood/grammar.blood blood/highlight.blood extras/examples/grammars.rs .build/deps
	python3 syntax/compile.py
	mkdir -p $(@D)
	cp .build/syntax/rules.h .build/syntax/tables.c $(@D)/

# Only the Python comparison suite needs a loadable version of fb_syntax.
$(SYNTAX_TEST): $(GRAMMAR)
	cd .build/syntax && $(BLOOD) build $(RELEASE_FLAGS) --emit cdylib -o ../libfullbleed_syntax.dylib

.PHONY: syntax-test
syntax-test: $(SYNTAX_TEST)
	cargo build --locked --release --example reference --manifest-path extras/Cargo.toml --target-dir .build/extras
	python3 tests/syntax.py
	mkdir -p .build/lexical
	cp blood/highlight.blood syntax/lexical/*.blood .build/lexical/
	cd .build/lexical && $(BLOOD) test --release

.build/ThirdParty.txt: .build/deps extras/notices.py extras/examples/credits.rs
	python3 extras/notices.py $@

run: build
	open $(APP)

test: syntax-test
	python3 tests/gallery.py
	cd blood && $(BLOOD) check && $(BLOOD) test && $(BLOOD) lint

smoke: build
smoke-intel: export APP := $(INTEL_APP)
smoke-intel: export FULLBLEED_INTEL_TEST := 1
smoke-intel: build-intel .build/fullbleed-test-intel
smoke smoke-intel:
	FULLBLEED_START_TEST=new python3 tests/smoke.py
	FULLBLEED_START_TEST=recent FULLBLEED_SITE_THEME=Light python3 tests/smoke.py
	FULLBLEED_START_TEST=skip python3 tests/smoke.py
	FULLBLEED_GALLERY_TEST=1 python3 tests/smoke.py
	FULLBLEED_SETTINGS_TEST=1 python3 tests/smoke.py
	python3 tests/smoke.py
	FULLBLEED_SYNTAX_TEST=1 python3 tests/smoke.py
	FULLBLEED_READING_TEST=1 python3 tests/smoke.py
	FULLBLEED_SIDEBAR_TEST=1 python3 tests/smoke.py
	FULLBLEED_RESIZE_TEST=1 python3 tests/smoke.py
	FULLBLEED_DROP_TEST=1 python3 tests/smoke.py
	FULLBLEED_PASTE_TEST=1 python3 tests/smoke.py
	FULLBLEED_TABLE_TEST=1 python3 tests/smoke.py
	FULLBLEED_LINK_TEST=1 python3 tests/smoke.py
	FULLBLEED_RTL_TEST=1 python3 tests/smoke.py
	FULLBLEED_PROPERTIES_TEST=1 python3 tests/smoke.py
	FULLBLEED_RENDER_TEST=1 python3 tests/smoke.py
	python3 tests/images.py
	python3 tests/agents.py

finder-test: build
	/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$(CURDIR)/$(APP)"
	swift -module-cache-path .build/modules tests/finder.swift

-include release.local.mk
export SIGN_IDENTITY NOTARY_KEYCHAIN_PROFILE NOTARY_TIMEOUT BLOOD
.PHONY: dmg dmg-art sign notarize sign-intel notarize-intel release download screenshots
dmg sign notarize sign-intel notarize-intel download:
	bash release/release.sh $@

release: test
	bash release/release.sh release

.PHONY: beta-assets sign-linux
sign-linux:
	bash release/sign-linux.sh

beta-assets: sign-linux
	bash release/beta.sh

dmg-art:
	node release/artwork.mjs

screenshots: build
	python3 tests/screenshots.py $(SHOT_ARGS)

.PHONY: site site-deploy site-card
site-card:
	node release/social.mjs

site:
	bash release/site.sh

site-deploy:
	bash release/site.sh --check-live
	WRANGLER_SEND_METRICS=false npx --yes wrangler@4.133.0 deploy --config site/wrangler.toml

# Linux uses the shared Markdown engine and pkg/ui with its own window host.
LINUX_SHARED := updates update_worker update_view agent_cli agent_common agent_transport mcp widgets start sidebar location_model tab_strip image_policy document_links clipboard paste_html settingsnav settings_widgets grammar highlight language_catalog \
	commands quickview find_widgets colorpicker contrast theme_builder appearance_shared pane_layout table_format \
	markdown_model markdown html export_markup blocks properties emoji diagrams \
	architecture architecture_blocks architecture_layout charts math math_grid \
	plan_gantt plan_git planning relations svg

LINUX_PREFIX ?= $(HOME)/.local
.PHONY: linux-stage linux linux-install linux-test linux-smoke linux-desktop-smoke linux-docker
# The container receives the host-generated grammar tables read-only.
linux-stage: $(if $(wildcard syntax/compile.py),$(GRAMMAR))
	sh linux/stage.sh $(addprefix blood/,$(addsuffix .blood,$(LINUX_SHARED)))

linux: linux-stage
	cd .build/linux/native && $(BLOOD) build fullbleed.main $(RELEASE_FLAGS) -o ../fullbleed

.PHONY: linux-package
linux-package: export BLOOD_CPU := generic
linux-package: RELEASE_FLAGS += --strip-blame
linux-package: linux $(if $(wildcard extras/notices.py),.build/ThirdParty.txt)
	bash release/linux.sh

linux-install: linux
	install -Dm755 .build/linux/fullbleed "$(DESTDIR)$(LINUX_PREFIX)/bin/fullbleed"
	install -Dm644 site/assets/app.png "$(DESTDIR)$(LINUX_PREFIX)/share/icons/hicolor/64x64/apps/fullbleed.png"
	install -Dm644 linux/fullbleed.png "$(DESTDIR)$(LINUX_PREFIX)/share/icons/hicolor/256x256/apps/fullbleed.png"
	if [ -z "$(DESTDIR)" ]; then sh linux/refresh-icons.sh "$(LINUX_PREFIX)/share/icons/hicolor"; fi
	install -Dm644 linux/fullbleed.desktop "$(DESTDIR)$(LINUX_PREFIX)/share/applications/fullbleed.desktop"
	install -Dm644 linux/fullbleed-themes.desktop "$(DESTDIR)$(LINUX_PREFIX)/share/applications/fullbleed-themes.desktop"
	if [ -z "$(DESTDIR)" ] && command -v update-desktop-database >/dev/null; then \
		update-desktop-database "$(LINUX_PREFIX)/share/applications"; \
	fi

linux-test: linux-stage
	cd .build/linux/native && $(BLOOD) test fullbleed

linux-smoke: linux
	sh linux/smoke.sh
	sh linux/roundtrip.sh

linux-desktop-smoke: linux
	sh linux/instance-smoke.sh
	sh linux/window-smoke.sh
	sh linux/scroll-smoke.sh
	sh linux/gif-smoke.sh
	sh linux/selection-smoke.sh
	sh linux/links-smoke.sh
	sh linux/rtl-smoke.sh
	sh linux/paste-smoke.sh
	sh linux/navigation-smoke.sh
	sh linux/print-smoke.sh
	sh linux/accessibility-smoke.sh
	sh linux/ime-smoke.sh
	sh linux/wayland-smoke.sh

linux-docker: $(GRAMMAR)
	docker build -t fullbleed-linux:dev -f linux/Dockerfile linux
	mkdir -p .build/linux
	docker run --rm -v "$(CURDIR)/Makefile:/work/Makefile:ro" \
		-v "$(CURDIR)/blood:/work/blood:ro" -v "$(CURDIR)/linux:/work/linux:ro" \
		-v "$(CURDIR)/icons:/work/icons:ro" -v "$(CURDIR)/examples:/work/examples:ro" \
		-v "$(CURDIR)/themes:/work/themes:ro" -v "$(CURDIR)/site/themes:/work/site/themes:ro" \
		-v "$(CURDIR)/site/assets/app.png:/work/site/assets/app.png:ro" -v "$(CURDIR)/.build/linux:/work/.build/linux" \
		fullbleed-linux:dev make linux-test linux-smoke linux-desktop-smoke
