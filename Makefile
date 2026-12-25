PINNED_BLOOD := $(HOME)/.blood/toolchains/v0.0.22/blood
BLOOD ?= $(if $(wildcard $(PINNED_BLOOD)),$(PINNED_BLOOD),blood)
RELEASE_FLAGS := --release --opt z
APP_FLAGS := $(RELEASE_FLAGS) --lto full
APP ?= FullBleed.app
GRAMMAR := blood/.blood/syntax/rules.h
SYNTAX_TEST := .build/libfullbleed_syntax.dylib
RES = $(APP)/Contents/Resources
APP_RESOURCES := .build/icon-output/Assets.car icons/languages.json .build/ThirdParty.txt
.PHONY: build build-dist run test smoke finder-test
# Keep separate binaries so switching profiles never reuses the wrong diagnostics.
build: .build/fullbleed $(APP_RESOURCES)
build-dist: APP := .build/distribution/FullBleed.app
build-dist: .build/fullbleed-dist $(APP_RESOURCES)

build build-dist:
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

.build/fullbleed-dist: override APP_FLAGS += --strip-blame
.build/fullbleed .build/fullbleed-dist: blood/*.blood blood/package.lock blood/*.m Makefile $(GRAMMAR)
	mkdir -p .build
	cd blood && $(BLOOD) build $(APP_FLAGS) -o ../$@

# Build the automation callbacks only for the disposable UI test copies.
.build/fullbleed-test: blood/*.blood blood/package.lock blood/*.m tests/*.m tests/settingsprobe.blood Makefile $(GRAMMAR)
	mkdir -p .build/ui-test/.blood
	cp -R blood/.blood/syntax .build/ui-test/.blood/
	cp blood/*.blood blood/package.lock .build/ui-test/
	cp tests/settingsprobe.blood .build/ui-test/
	printf '%s\n' '#define FULLBLEED_UI_TESTS 1' '#include "../../blood/host.m"' > .build/ui-test/host.m
	cd .build/ui-test && $(BLOOD) build $(APP_FLAGS) -o ../fullbleed-test

.build/icon-output/Assets.car: fullbleed-icon.png icons/icon.json icon.py
	python3 icon.py

.build/deps: extras/Cargo.toml extras/Cargo.lock
	mkdir -p .build
	cargo fetch --locked --manifest-path extras/Cargo.toml
	touch $@

$(GRAMMAR): syntax/*.blood syntax/convert/*.blood syntax/package.lock syntax/*.c syntax/*.py blood/grammar.blood blood/highlight.blood extras/examples/grammars.rs .build/deps
	python3 syntax/compile.py
	mkdir -p blood/.blood/syntax
	cp .build/syntax/rules.h .build/syntax/tables.c blood/.blood/syntax/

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
	FULLBLEED_TABLE_TEST=1 python3 tests/smoke.py
	FULLBLEED_PROPERTIES_TEST=1 python3 tests/smoke.py
	FULLBLEED_RENDER_TEST=1 python3 tests/smoke.py
	python3 tests/images.py
	python3 tests/agents.py

finder-test: build
	/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$(CURDIR)/$(APP)"
	swift -module-cache-path .build/modules tests/finder.swift

-include release.local.mk
export SIGN_IDENTITY NOTARY_KEYCHAIN_PROFILE NOTARY_TIMEOUT BLOOD
.PHONY: dmg dmg-art sign notarize release download screenshots
dmg sign notarize download:
	bash release/release.sh $@

release: test
	bash release/release.sh release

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
