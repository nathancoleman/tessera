.PHONY: test app dmg run install icon clean

test:
	swift test

app:
	scripts/build-app.sh

dmg: app
	scripts/make-dmg.sh

run: app
	-pkill -x Tessera
	open build/Tessera.app

install: app
	-pkill -x Tessera
	rm -rf /Applications/Tessera.app
	cp -R build/Tessera.app /Applications/
	open /Applications/Tessera.app

icon:
	swift scripts/make-icon.swift .

clean:
	rm -rf .build build
