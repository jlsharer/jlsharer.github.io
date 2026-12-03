// Puts the visitor's system first on the public download site (design D5,
// R9). Without this script every page still works: the button opens the
// Download page, the cards stay in a fixed order and every guide shows.
// It reads nothing but the browser's own system hints and sends nothing.

(function () {
  "use strict";

  function detect() {
    var hints = navigator.userAgentData;
    if (hints && hints.mobile) return "other";
    var text = (
      (hints && hints.platform) ||
      navigator.userAgent ||
      ""
    ).toLowerCase();
    if (
      /android|iphone|ipad|ipod|mobile/.test(navigator.userAgent.toLowerCase())
    ) {
      return "other";
    }
    if (text.indexOf("win") !== -1) return "windows";
    if (text.indexOf("mac") !== -1) return "mac";
    if (text.indexOf("linux") !== -1 || text.indexOf("x11") !== -1)
      return "linux";
    return "other";
  }

  function readData() {
    var node = document.getElementById("os-data");
    if (!node) return null;
    try {
      return JSON.parse(node.textContent);
    } catch (error) {
      return null;
    }
  }

  function setButton(data, system) {
    var choice = data[system] || data.other;
    var button = document.querySelector("[data-os-button]");
    if (button) {
      button.setAttribute("href", choice.url);
      var label = button.querySelector("[data-os-label]");
      if (label) label.textContent = choice.button;
    }
    var fine = document.querySelector("[data-os-fine]");
    if (fine) fine.textContent = choice.fine;
  }

  function setCards(system) {
    var card = document.querySelector('[data-platform="' + system + '"]');
    if (!card) return;
    card.setAttribute("data-yours", "");
    card.parentNode.insertBefore(card, card.parentNode.firstElementChild);
    var tag = card.querySelector("[data-yours-tag]");
    if (tag) tag.hidden = false;
  }

  function setGuides(system) {
    var guides = document.querySelectorAll("[data-guide]");
    var known =
      system !== "other" &&
      document.querySelector('[data-guide="' + system + '"]');
    for (var index = 0; index < guides.length; index += 1) {
      var name = guides[index].getAttribute("data-guide");
      guides[index].hidden = known ? name !== system : name !== "other";
    }
  }

  function setCopy() {
    if (!navigator.clipboard) return;
    var buttons = document.querySelectorAll(".cmd button");
    for (var index = 0; index < buttons.length; index += 1) {
      var button = buttons[index];
      button.hidden = false;
      button.addEventListener("click", function (event) {
        var target = event.currentTarget;
        var code = target.parentNode.querySelector("code");
        var label = target.textContent;
        navigator.clipboard.writeText(code.textContent).then(function () {
          target.textContent = "Copied";
          setTimeout(function () {
            target.textContent = label;
          }, 1500);
        });
      });
    }
  }

  var data = readData();
  if (!data) return;
  var system = detect();
  setButton(data, system);
  if (system !== "other") setCards(system);
  setGuides(system);
  setCopy();
})();
