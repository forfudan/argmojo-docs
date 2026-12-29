# argmojo-docs

The online book of [ArgMojo](https://github.com/forfudan/argmojo), built with
[mdBook](https://rust-lang.github.io/mdBook/). It will be served at
<https://argmojo.mojo-lang.com/>.

The book has no text of its own. Every page comes from argmojo's user manual,
[`docs/user_manual.md`](https://github.com/forfudan/argmojo/blob/main/docs/user_manual.md).
A script cuts the manual into pages at build time. To change a page, edit the
manual in argmojo.

## Build and preview

You need Python 3. `scripts/build.sh` uses mdBook v0.5.4: the `mdbook` on
`PATH` if it is that version, or else the release it downloads once into
`.cache/`.

```sh
bash scripts/build.sh                                   # every version in versions.txt
ARGMOJO_MANUAL=../argmojo/docs/user_manual.md bash scripts/build.sh   # / only, from a local copy
ARGMOJO_REF=main bash scripts/build.sh                  # / from another tag or branch
```

The site is written to `book/`. To look at it with the version menu, serve that folder, e.g. `python3 -m http.server -d book`. To preview while you edit the manual (after
one `build.sh`, which fetches mdbook):

```sh
python3 scripts/split_manual.py --manual ../argmojo/docs/user_manual.md
.cache/mdbook-v0.5.4/mdbook serve --open -d .cache/serve   # or `mdbook serve` if yours is v0.5.4
```

Run the split again after each change to the manual. `mdbook serve` then
reloads the page. It shows one version and no version menu; `-d .cache/serve` keeps it from overwriting the site in `book/`.

## Where things are

| Path | What it is |
| --- | --- |
| `versions.txt` | the versions the site shows, and where |
| `book.toml` | the mdBook settings |
| `scripts/split_manual.py` | cuts the manual into `src/` and writes `src/SUMMARY.md` |
| `scripts/build.sh` | runs the split, then `mdbook build`, for each version; fails on any mdbook warning |
| `theme/index.hbs` | mdBook's own template with three changes (see below) |
| `theme/ink.css` | the Ink colours, light and dark |
| `theme/custom.css` | the reading width, the line height, the page notes, the version menu, code wrapping on phones, and printing |
| `theme/head.hbs` | link-preview tags for every page, and the list of versions |
| `theme/favicon.svg` | the tab icon |
| `theme/search-dots.js` | splits a search at dots |
| `theme/version-menu.js` | the version menu, and the note on pages that are not the latest release |
| `scripts/patch_search.js` | lets the search find a method by its own name |
| `redirects.txt` | old page paths and where they moved |
| `src/` | the pages; written by the script, not committed |
| `.github/workflows/build.yml` | checks that the book builds |

## How the manual is cut

The manual carries HTML comments that GitHub does not show:

```md
<!-- mdbook: page file="subcommands.md" -->
## Subcommands
```

- `page` starts a new page. The page runs to the next `page` comment. `file`
  is the page's path under `src/`. `title="..."` sets the name in the sidebar;
  without it, the name is the first heading of the page. A page `a/b.md` is
  listed under `a/index.md`.
- `<!-- mdbook: part title="Appendices" -->` puts a part title in the sidebar,
  above the next page.
- `<!-- mdbook: skip -->` and `<!-- mdbook: end skip -->` leave the lines
  between them out of the book. The manual's own table of contents is left
  out this way, because the sidebar does the same job.

On each page, the script moves the headings up so that the first one is `#`,
and removes the `<!-- omit from toc -->` markers. A link to `#anchor` in the
manual is pointed at the page that now holds that heading. A relative link to
a file in argmojo is pointed at GitHub. A link to an anchor that does not exist
stops the build.

The script also adds two notes to each page. Under the title, a page with
Mojo examples says that they assume `from argmojo import Argument, Command`
(unless the page already imports from argmojo). At the end, every page says which
argmojo branch or tag it was built from and links to its line in the manual.
After the build, `scripts/build.sh` writes `sitemap.xml` and `robots.txt`
from `src/SUMMARY.md`.

mdBook's search splits words only at spaces and dashes, so `result.get_flag()`
would be found only as `result.get_flag`. After the build,
`scripts/patch_search.js` (Node) also stores each part of a word that starts
after a dot or an underscore: `get_flag` and `flag`, `init` for
`self.__init__`. `theme/search-dots.js` splits a typed query the same way, so
`Command.add_argument` works too.

When a page is renamed or merged, add its old path to `redirects.txt`. The
build then writes a page at the old path that sends readers to the new one.
It does so only once the old page is gone, so the two repositories can change
in either order.

A new section in the manual that has no `page` comment becomes part of the
page above it. To give it a page of its own, add a `page` comment above its
heading.

## Which version of the manual

The site shows each version in `versions.txt`, one line each: the folder it is served at, the argmojo branch or tag it is built from, and its name in the version menu.

| Path | Built from |
| --- | --- |
| `/` | the latest release, `v0.11.0`; the default, so old links keep working |
| `/dev/` | argmojo `main`, with a note at the top of each page that it may describe features not released yet |

After each release, change the first line to the new tag. An older release can be added as a line `/vX.Y.Z/`, but only from `v0.11.0` on: earlier manuals have no `mdbook:` comments.

The menu in the top bar goes to the same page in the other version, or to its front page if it has no such page. The build writes the list it reads, `versions.js`, at the site root. Every version is built again on each deploy, as Cloudflare replaces the whole site.

Only the book at `/` has a sitemap. The other versions are sent with the header `X-Robots-Tag: noindex` (from `book/_headers`), so a search engine shows the release. Each version has its own search, 404 page and redirects. The edit button always opens the manual on `main`, the only place it can be changed.

## The theme

The Ink theme comes from
[yumete-docs](https://github.com/forfudan/yumete-docs): the colours in
`theme/ink.css` and the reading width in `theme/custom.css`.

`theme/index.hbs` is the default template of mdBook v0.5.4 with three
changes, each marked with an `argmojo-docs edit` comment:

1. The theme menu offers Auto, Ink and Ink dark. Ink and Ink dark are
   mdBook's `light` and `coal` themes, recoloured by `ink.css`; Auto follows
   the system setting.
2. ```` ```mojo ```` blocks are coloured as Python, because highlight.js has no
   Mojo.
3. The browser bar takes the page's colours instead of white.

The template has to match the mdBook version. To move to a new mdBook:

```sh
mdbook init --theme /tmp/fresh        # with the new mdbook; answer the questions
diff /tmp/fresh/theme/index.hbs theme/index.hbs   # shows only the three edits
```

Copy the new `index.hbs` over ours, apply the three edits again, change
`MDBOOK_VERSION` in `scripts/build.sh`, and check that `ink.css` covers any
new colour variables in the new `css/variables.css`.

## Deploying to Cloudflare

Cloudflare builds the site from this repository and serves it as a Worker
with static assets. `wrangler.jsonc` tells it to serve the `book/` folder.

1. Cloudflare dashboard → **Workers & Pages** → **Create** → import this
   repository.
2. Build settings:
   - Build command: `bash scripts/build.sh`
   - Deploy command: `npx wrangler deploy`
   - Optional variable `ARGMOJO_REF`: the argmojo branch or tag to build `/`
     from (default: the first line of `versions.txt`).
3. Save and deploy. Each push to `main` rebuilds the site.
4. **Settings** → **Domains & Routes** → add the custom domain
   `argmojo.mojo-lang.com`. If the DNS of `mojo-lang.com` is on Cloudflare, it
   adds the record itself.

A change to the manual in argmojo does not push anything here. To bring it to
the site, create a deploy hook in the Worker (**Settings** → **Builds** →
**Deploy Hooks**, branch `main`) and save its URL as the secret
`CLOUDFLARE_DEPLOY_HOOK` in the **argmojo** repository. argmojo's workflow
`.github/workflows/rebuild_book.yaml` calls it when `docs/user_manual.md`
changes on `main`, which brings the change to `/dev/`. The build fetches a branch at its latest commit, so it does not get a cached copy from before the push. Retrying the latest build in the Cloudflare dashboard does
the same by hand.

The build needs the `mdbook:` comments in the manual. An argmojo branch without
them stops the split with "no `mdbook: page` comment in the manual".

## Licence

Apache 2.0, as argmojo is.
