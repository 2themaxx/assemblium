/* Assemblium AdBlock MV3 content script */
window.__assembliumAdblockActive = true;

(function () {
  var hidden = 0;
  var ads = document.querySelectorAll(".ad-banner, .sponsored-ad, [data-ad-slot]");
  for (var i = 0; i < ads.length; i++) {
    ads[i].style.display = "none";
    hidden++;
  }

  if (typeof chrome !== "undefined" && chrome.storage && chrome.storage.local) {
    chrome.storage.local.set({ adblock_active: "1", cosmetic_hidden: String(hidden) });
  }

  var badge = document.getElementById("assemblium-adblock-badge");
  if (badge) {
    badge.textContent = "AdBlock Active (" + hidden + " hidden)";
  }
})();
