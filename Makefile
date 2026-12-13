.PHONY: all install update

all: update
	$(MAKE) install

install:
	./install.sh

update:
	./update.sh
