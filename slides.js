// Turns the harness guide's slides (site/guide.mjs). Without this script
// the page is one long article; with it, one slide shows at a time, moved
// by the buttons, the arrow keys or a link to a slide's id. The address
// keeps the slide's id, so a link to one slide opens on it. It stores
// nothing and asks the network for nothing.

(function () {
  "use strict";

  var deck = document.querySelector("[data-deck]");
  var bar = document.querySelector("[data-deck-bar]");
  if (!deck || !bar) return;

  var slides = Array.prototype.slice.call(deck.querySelectorAll(".slide"));
  if (slides.length === 0) return;

  var previous = bar.querySelector("[data-deck-previous]");
  var next = bar.querySelector("[data-deck-next]");
  var all = bar.querySelector("[data-deck-all]");
  var count = bar.querySelector("[data-deck-count]");
  var progress = bar.querySelector("[data-deck-progress]");
  var keys = document.querySelector("[data-deck-keys]");
  var partLinks = Array.prototype.slice.call(
    document.querySelectorAll("[data-part-link]"),
  );

  var current = 0;
  var showingAll = false;

  function indexOfHash() {
    var id = window.location.hash.replace(/^#/, "");
    if (!id) return -1;
    for (var i = 0; i < slides.length; i += 1) {
      if (slides[i].id === id) return i;
    }
    return -1;
  }

  function headingOf(slide) {
    var heading = slide.querySelector("h2");
    return heading ? heading.textContent : "";
  }

  function render() {
    slides.forEach(function (slide, index) {
      slide.hidden = !showingAll && index !== current;
    });
    deck.toggleAttribute("data-one", !showingAll);

    var slide = slides[current];
    var label = count
      .getAttribute("data-template")
      .replace("{n}", String(current + 1))
      .replace("{total}", String(slides.length));
    count.textContent = showingAll ? "" : label + ": " + headingOf(slide);
    progress.style.width = ((current + 1) / slides.length) * 100 + "%";

    previous.disabled = showingAll || current === 0;
    next.disabled = showingAll || current === slides.length - 1;
    all.setAttribute("aria-pressed", showingAll ? "true" : "false");
    all.textContent = all.getAttribute(
      showingAll ? "data-label-one" : "data-label-all",
    );
    if (keys) keys.hidden = showingAll;

    var part = slide.getAttribute("data-part");
    partLinks.forEach(function (link) {
      if (!showingAll && link.getAttribute("data-part-link") === part) {
        link.setAttribute("aria-current", "step");
      } else {
        link.removeAttribute("aria-current");
      }
    });
  }

  function show(index, options) {
    current = Math.max(0, Math.min(slides.length - 1, index));
    render();
    var slide = slides[current];
    if (!options || options.address !== false) {
      window.history.replaceState(null, "", "#" + slide.id);
    }
    if (showingAll) {
      slide.scrollIntoView({ block: "start" });
    } else if (deck.getBoundingClientRect().top < 0) {
      // The reader had scrolled into a long slide: start the next at its top.
      deck.scrollIntoView({ block: "start" });
    }
  }

  previous.addEventListener("click", function () {
    show(current - 1);
  });

  next.addEventListener("click", function () {
    show(current + 1);
  });

  all.addEventListener("click", function () {
    showingAll = !showingAll;
    show(current);
  });

  window.addEventListener("hashchange", function () {
    var index = indexOfHash();
    if (index >= 0) show(index, { address: false });
  });

  document.addEventListener("keydown", function (event) {
    if (showingAll) return;
    if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) {
      return;
    }
    var tag = event.target && event.target.tagName;
    if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return;

    var target = null;
    if (event.key === "ArrowRight" || event.key === "PageDown") {
      target = current + 1;
    } else if (event.key === "ArrowLeft" || event.key === "PageUp") {
      target = current - 1;
    } else if (event.key === "Home") {
      target = 0;
    } else if (event.key === "End") {
      target = slides.length - 1;
    }
    if (target === null) return;
    if (target < 0 || target > slides.length - 1) return;
    event.preventDefault();
    show(target);
  });

  bar.hidden = false;
  var start = indexOfHash();
  show(start >= 0 ? start : 0, { address: start >= 0 });
})();
