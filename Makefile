.PHONY: tools clean-tools build test test-planning package clean

tools:
	scripts/build-ffmpeg.sh

build:
	swift build

test:
	swift test

test-planning:
	swift test --filter "EncodePlanner|BloatGuard|CRFLadder|AudioRules|ContainerRules|PathSupport|ProgressParser"

package:
	./package.sh

clean-tools:
	rm -rf .tools .tools-build

clean:
	rm -rf .build dist
