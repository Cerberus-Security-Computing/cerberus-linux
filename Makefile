EXTRA ?=
HOST ?=
ISO ?=

.PHONY: deps iso verify release clean

deps:
	@sh scripts/bootstrap.sh

iso:
	@sh scripts/build-iso.sh $(EXTRA)

verify:
	@bash scripts/verify.sh $(HOST)

release:
	@bash scripts/release.sh $(ISO)

clean:
	rm -rf build images tmp reports
