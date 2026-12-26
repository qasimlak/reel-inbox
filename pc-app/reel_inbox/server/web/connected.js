"use strict";
document.querySelector("#copy-address").onclick = () => {
  const box = document.querySelector("#address");
  box.focus(); box.select(); box.setSelectionRange(0, box.value.length);
  // The clipboard feature needs a secure page, which a home network address cannot be.
  const copied = document.execCommand("copy");
  document.querySelector("#copied").textContent = copied
    ? "Copied." : "Touch and hold the address, then choose Copy.";
};
