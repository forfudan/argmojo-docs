// The version menu in the top bar, and a note at the top of every page that
// is not the latest release. The versions come from /versions.js, which
// scripts/build.sh writes from versions.txt; theme/head.hbs loads it. Without
// it, as under `mdbook serve`, there is no menu.
(function () {
  var versions = window.BOOK_VERSIONS;
  if (!versions || versions.length < 2) return;

  // The version of this page is the one whose folder the path starts with;
  // the book at / holds all the others, so it is checked last.
  var here = location.pathname;
  var current = versions[0];
  for (var i = 1; i < versions.length; i++) {
    if (here.indexOf(versions[i].path) === 0 || here + "/" === versions[i].path) {
      current = versions[i];
    }
  }
  // The page within its book, e.g. `quick-start`, `subcommands/` or ``.
  var rel = here.slice(current.path.length);
  var key = rel.replace(/\.html$/, "").replace(/(^|\/)index$/, "$1");

  // The same page in another version, or its front page if it has none.
  function target(v) {
    if (v.pages.indexOf(key) >= 0) return v.path + rel + location.hash;
    return v.path;
  }

  var buttons = document.querySelector("#mdbook-menu-bar .right-buttons, .right-buttons");
  if (buttons) {
    var select = document.createElement("select");
    select.className = "version-menu";
    // After Back, show the version of this page, not the one last picked.
    select.autocomplete = "off";
    window.addEventListener("pageshow", function () {
      select.value = current.path;
    });
    select.title = "Version of the manual";
    select.setAttribute("aria-label", "Version of the manual");
    versions.forEach(function (v) {
      var option = document.createElement("option");
      option.value = v.path;
      option.textContent = v.label;
      option.selected = v === current;
      select.appendChild(option);
    });
    select.addEventListener("change", function () {
      versions.forEach(function (v) {
        if (v.path === select.value) location.href = target(v);
      });
    });
    buttons.insertBefore(select, buttons.firstChild);
  }

  if (current === versions[0]) return;
  var main = document.querySelector("#mdbook-content main");
  if (!main) return;
  var latest = versions[0];
  var note = document.createElement("div");
  note.className = "version-note";
  var link = '<a href="' + target(latest) + '">' + latest.ref + "</a>";
  var project = window.BOOK_PROJECT || "";
  note.innerHTML =
    current.branch
      ? "This is the manual of " + project + " <code>" + current.ref + "</code>. It may describe " +
        "features that are not released yet. The latest release is " + link + "."
      : "This is the manual of an older release, " + current.ref +
        ". The latest release is " + link + ".";
  main.insertBefore(note, main.firstChild);
})();
