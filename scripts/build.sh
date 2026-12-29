#!/usr/bin/env bash
# Builds the site into book/: one book for each line of versions.txt.
#
#   bash scripts/build.sh                                   # every version in versions.txt
#   ARGMOJO_REF=main bash scripts/build.sh                  # the book at / from another ref
#   ARGMOJO_MANUAL=../argmojo/docs/user_manual.md bash scripts/build.sh   # / only, from a local copy
#
# For each version it splits the manual at that ref (scripts/split_manual.py),
# then runs `mdbook build`. The first line of versions.txt is served at /, the
# others in their own folders, such as /dev/. It uses the mdbook on PATH when
# that is the pinned version. Otherwise, as on the Cloudflare build image, it
# downloads the pinned release once into .cache/. Any warning from mdbook
# fails the build, so a broken page cannot reach the site.
set -euo pipefail

# The release that theme/index.hbs was copied from. The template has to
# match the mdbook that renders it, so change both together (see README.md).
MDBOOK_VERSION=v0.5.4

# The project, its repository and the site; the rest of the build is the same
# for every site that copies it.
PROJECT=argmojo
REPO=https://github.com/forfudan/argmojo
SITE=https://argmojo.mojo-lang.com

# A relative ARGMOJO_MANUAL is read from where you are, not from the book.
if [[ -n ${ARGMOJO_MANUAL:-} ]]; then
    ARGMOJO_MANUAL=$(cd "$(dirname "$ARGMOJO_MANUAL")" && pwd)/$(basename "$ARGMOJO_MANUAL")
fi
cd "$(dirname "$0")/.."

if command -v mdbook > /dev/null && [[ $(mdbook --version) == "mdbook $MDBOOK_VERSION" ]]; then
    MDBOOK=mdbook
else
    case "$(uname -s)-$(uname -m)" in
        Linux-x86_64) target=x86_64-unknown-linux-gnu ;;
        Linux-aarch64) target=aarch64-unknown-linux-musl ;;
        Darwin-arm64) target=aarch64-apple-darwin ;;
        Darwin-x86_64) target=x86_64-apple-darwin ;;
        *)
            echo "build.sh: no mdbook release for this machine; install mdbook $MDBOOK_VERSION" >&2
            exit 1
            ;;
    esac
    MDBOOK=.cache/mdbook-$MDBOOK_VERSION/mdbook
    if [[ ! -x $MDBOOK ]]; then
        mkdir -p "$(dirname "$MDBOOK")"
        url=https://github.com/rust-lang/mdBook/releases/download/$MDBOOK_VERSION/mdbook-$MDBOOK_VERSION-$target.tar.gz
        echo "build.sh: downloading $url"
        curl -sSfL "$url" | tar -xz -C "$(dirname "$MDBOOK")"
    fi
fi
# The search finds a method by its own name: `get_flag` finds
# `result.get_flag()` (see scripts/patch_search.js). Node is on the Cloudflare
# build image, which needs it for wrangler.
if ! command -v node > /dev/null; then
    echo "build.sh: node is needed to patch the search index; install Node.js" >&2
    exit 1
fi

# The versions to build, as "path ref label" lines. ARGMOJO_REF replaces the
# ref of the first line; ARGMOJO_MANUAL builds the first line only.
versions=()
while read -r path ref label || [[ -n ${path:-} ]]; do
    [[ -z $path || $path == \#* ]] && continue
    if [[ -z ${ref:-} ]]; then
        echo "build.sh: versions.txt: no ref for $path" >&2
        exit 1
    fi
    if [[ ${#versions[@]} -eq 0 ]]; then
        if [[ $path != / ]]; then
            echo "build.sh: the first line of versions.txt must be served at /" >&2
            exit 1
        fi
        if [[ -n ${ARGMOJO_REF:-} ]]; then
            ref=$ARGMOJO_REF
            label=$ref
        fi
    elif [[ -n ${ARGMOJO_MANUAL:-} ]]; then
        break
    elif [[ ! $path =~ ^/[a-z0-9][a-z0-9.-]*/$ ]]; then
        # One folder, with a slash at each end: `/dev` would also match the
        # page /developer-validation.
        echo "build.sh: versions.txt: $path is not a folder such as /dev/ or /v0.11.0/" >&2
        exit 1
    fi
    versions+=("$path"$'\t'"$ref"$'\t'"${label:-$ref}")
done < versions.txt
if [[ ${#versions[@]} -eq 0 ]]; then
    echo "build.sh: versions.txt lists no versions" >&2
    exit 1
fi
rm -rf book .cache/out .cache/src .cache/versions.tsv
mkdir -p .cache/out .cache/src
for version in "${versions[@]}"; do
    IFS=$'\t' read -r path ref label <<< "$version"
    if [[ $path == / ]]; then
        name=_root
        srcdir=src # so that `mdbook serve` shows the release
    else
        name=${path//\//}
        srcdir=.cache/src/$name
    fi
    echo "build.sh: $path from $ref"

    sha=
    if [[ -n ${ARGMOJO_MANUAL:-} ]]; then
        python3 scripts/split_manual.py --manual "$ARGMOJO_MANUAL" --ref "$ref" --out "$srcdir"
    else
        # A branch is fetched at its latest commit: raw.githubusercontent.com
        # caches a branch name for minutes, so a build that a push starts
        # would otherwise get the manual from before the push. Links on the
        # pages still name the branch.
        sha=$(git ls-remote --heads "$REPO" "refs/heads/$ref" | cut -f1)
        if [[ -n $sha ]]; then
            manual=.cache/manual-$name.md
            curl -sSfL "${REPO/github.com/raw.githubusercontent.com}/$sha/docs/user_manual.md" -o "$manual"
            python3 scripts/split_manual.py --manual "$manual" --ref "$ref" --out "$srcdir"
        else
            python3 scripts/split_manual.py --ref "$ref" --out "$srcdir"
        fi
    fi
    # For versions.js: a branch, such as main, gets the "not released yet" note.
    printf '%s\t%s\t%s\t%s\n' "$path" "$ref" "$label" "${sha:+branch}" >> .cache/versions.tsv

    # Each book has its own output folder, as mdbook empties the folder it
    # builds into. site-url lets the 404 page of /dev/ find its styles.
    out=.cache/out/$name
    MDBOOK_BOOK__SRC="$srcdir" MDBOOK_OUTPUT__HTML__SITE_URL="$path" \
        "$MDBOOK" build -d "$out" 2>&1 | tee ".cache/build-$name.log"
    if grep -E 'WARN|ERROR' ".cache/build-$name.log" > /dev/null; then
        echo "build.sh: mdbook printed a warning; see above" >&2
        exit 1
    fi
    if ! grep -q "<base href=\"$path\">" "$out/404.html"; then
        echo "build.sh: the 404 page of $path does not use site-url $path" >&2
        exit 1
    fi
    node scripts/patch_search.js "$out"

    # A page at each old path in redirects.txt that sends the reader on, once
    # the old page is gone.
    OUT=$out BASE=$path python3 - <<'PY'
import html, os
out, base = os.environ["OUT"], os.environ["BASE"]
for line in open("redirects.txt", encoding="utf-8"):
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    old, new = line.split()
    path = os.path.join(out, old)
    if os.path.exists(path):
        continue
    url = base + new
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(
            '<!DOCTYPE html>\n<meta charset="utf-8">\n<title>Moved</title>\n'
            '<meta http-equiv="refresh" content="0; url=%s">\n'
            '<link rel="canonical" href="%s">\n'
            '<p>This page has moved to <a href="%s">%s</a>.</p>\n'
            % ((html.escape(url),) * 4)
        )
PY
done

# The site: the first book at /, each other one in its folder.
mv .cache/out/_root book
for version in "${versions[@]:1}"; do
    IFS=$'\t' read -r path ref label <<< "$version"
    name=${path//\//}
    if [[ -e book/$name ]]; then
        echo "build.sh: the book at / already has $name, which $path needs" >&2
        exit 1
    fi
    mv ".cache/out/$name" "book/$name"
    rm -f "book/$name/CNAME"
done

# versions.js for the version menu (theme/version-menu.js), _headers that
# keep the other versions out of search engines, and a sitemap and a
# robots.txt for the book at /. A page `a/index.md` is served at `a/`, any
# other `a/b.md` at `a/b`.
PROJECT=$PROJECT SITE=$SITE python3 - <<'PY'
import json, os, re

def pages(summary):
    files = re.findall(r"\]\(([^)]+\.md)\)", open(summary, encoding="utf-8").read())
    keys = ["", "print"]
    for f in files:
        keys.append(f[: -len("index.md")] if f.endswith("index.md") else f[:-3])
    return files, keys

versions = []
for line in open(".cache/versions.tsv", encoding="utf-8"):
    path, ref, label, kind = line.rstrip("\n").split("\t")
    src = "src" if path == "/" else os.path.join(".cache/src", path.strip("/"))
    versions.append({"path": path, "ref": ref, "label": label, "branch": kind == "branch",
                     "pages": pages(os.path.join(src, "SUMMARY.md"))[1]})
with open("book/versions.js", "w", encoding="utf-8") as f:
    f.write("window.BOOK_PROJECT = %s;\n" % json.dumps(os.environ["PROJECT"]))
    f.write("window.BOOK_VERSIONS = %s;\n" % json.dumps(versions, ensure_ascii=False))

with open("book/_headers", "w", encoding="utf-8") as f:
    for v in versions[1:]:  # `/dev/*` covers `/dev/` too
        f.write("%s*\n  X-Robots-Tag: noindex\n" % v["path"])

site = os.environ["SITE"] + "/"
files = pages("src/SUMMARY.md")[0]
urls = [site]
for f in files[1:]:
    urls.append(site + (f[: -len("index.md")] if f.endswith("index.md") else f[:-3]))
with open("book/sitemap.xml", "w", encoding="utf-8") as out:
    out.write('<?xml version="1.0" encoding="UTF-8"?>\n')
    out.write('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n')
    out.writelines("  <url><loc>%s</loc></url>\n" % u for u in urls)
    out.write("</urlset>\n")
with open("book/robots.txt", "w", encoding="utf-8") as out:
    out.write("User-agent: *\nAllow: /\nSitemap: %ssitemap.xml\n" % site)
PY
echo "build.sh: the site is in book/"
