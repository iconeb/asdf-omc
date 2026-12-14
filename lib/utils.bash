#!/usr/bin/env bash

set -euo pipefail

GH_REPO="https://github.com/gmeghnag/omc"
TOOL_NAME="omc"

fail() {
	echo -e "asdf-$TOOL_NAME: $*" >&2
	exit 1
}

curl_opts=(-fsSL)

# NOTE: You might want to remove this if omc is not hosted on GitHub releases.
if [ -n "${GITHUB_API_TOKEN:-}" ]; then
	curl_opts=("${curl_opts[@]}" -H "Authorization: token $GITHUB_API_TOKEN")
fi

# Sort semver-ish tags: numeric triples first, pre-releases (e.g. 1.2.3-rc.1)
# before their corresponding stable release.
sort_versions() {
	awk '
		{
			tag = $0
			sub(/^v/, "", tag)
			split(tag, semver, /[.-]/)
			key = sprintf("%08d.%08d.%08d", semver[1], semver[2], semver[3])
			stable = (tag ~ /-/) ? 0 : 1
			printf "%s %d %s\n", key, stable, tag
		}' |
		LC_ALL=C sort -k 1,1 -k 2,2 | awk '{print $3}'
}

list_github_tags() {
	git ls-remote --tags --refs "$GH_REPO" |
		grep -o 'refs/tags/.*' | cut -d/ -f3- |
		sed 's/^v//' # NOTE: You might want to adapt this sed to remove non-version strings from tags
}

list_all_versions() {
	list_github_tags | sort_versions
}

download_release() {
	local version filename url
	version="$1"
	filename="$2"

	local os arch
	case "$(uname -s)" in
	Linux) os="Linux" ;;
	Darwin) os="Darwin" ;;
	*)
		fail "Unsupported operating system: $(uname -s) (omc ships binaries for linux and darwin)"
		;;
	esac

	case "$(uname -m)" in
	x86_64 | amd64) arch="x86_64" ;;
	aarch64 | arm64) arch="arm64" ;;
	ppc64le) arch="ppc64le" ;;
	*)
		fail "Unsupported architecture: $(uname -m)"
		;;
	esac

	# https://github.com/gmeghnag/omc/releases/download/v3.20.1/omc_Linux_x86_64.tar.gz
	url="$GH_REPO/releases/download/v${version}/${TOOL_NAME}_${os}_${arch}.tar.gz"

	echo "* Downloading $TOOL_NAME release $version from $url..."
	curl "${curl_opts[@]}" -o "$filename" -C - "$url" || fail "Could not download $url"
}

install_version() {
	local install_type="$1"
	local version="$2"
	local install_path="${3%/bin}/bin"

	if [ "$install_type" != "version" ]; then
		fail "asdf-$TOOL_NAME supports release installs only"
	fi

	(
		mkdir -p "$install_path"

		local binary
		binary="${ASDF_DOWNLOAD_PATH}/${TOOL_NAME}"
		[ -f "$binary" ] || fail "Expected $binary to exist in the downloaded release."

		cp -r "$ASDF_DOWNLOAD_PATH"/* "$install_path"

		# Smoke test the binary to catch, e.g., platform or architecture mismatches.
		"${install_path}/${TOOL_NAME}" --help >/dev/null 2>&1 ||
			fail "The downloaded $TOOL_NAME binary failed to run on this system."

		echo "$TOOL_NAME $version installation was successful!"
	) || (
		rm -rf "$install_path"
		fail "An error occurred while installing $TOOL_NAME $version."
	)
}
