# Enigma2 opkg feed

This feed contains the OpenATV packages [PLi-FullNightHD](https://github.com/skyjet18/skin-PLiHD) and [MakeMePLi](https://github.com/skyjet18/enigma2-plugin-systemplugins-makemepli).

## Set up the feed

After the first successful workflow run, add the feed on a compatible receiver:

```sh
echo 'src/gz skyjet18 https://raw.githubusercontent.com/skyjet18/enigma2-plugins-repo/main/feed' > /etc/opkg/skyjet18.conf
opkg update
opkg install enigma2-plugin-skins-plihd-fullnighthd enigma2-plugin-systemplugins-makemepli
```

The receiver needs HTTPS support in opkg and a working CA certificate store. This feed is unsigned; images that require signed feeds need their signature policy configured appropriately. Restart the Enigma2 GUI after installation. The skin is intended for OpenATV 8.x; select it in the skin setup.

## Publishing

Push this repository to GitHub's `main` branch and enable Actions with permission to write repository contents. Run **Build opkg feed** manually in GitHub Actions for the first publication and subsequent updates. It checks for new commits on the skin's `openatv` branch and MakeMePLi's `main` branch. It rebuilds both packages only when their source revisions change, records those revisions in `sources.txt`, and commits the packages and regenerated index to the default branch. Older packages are retained so clients with a cached index can still download them.

Versions use the UTC date and GitHub Actions run number, allowing multiple builds on the same day to upgrade correctly. The feed URL above assumes that this repository is public and its default branch remains `main`. GitHub branch protection must allow the workflow to push; a failed push leaves the feed unchanged.

To run the feed integration test locally, pass paths to clean Git checkouts of both sources:

```sh
bash tests/test-feed.sh /path/to/skin-PLiHD /path/to/makemepli
```
