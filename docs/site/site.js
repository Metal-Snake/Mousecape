// The Copy button next to the Homebrew commands.
const copy = document.getElementById("copy");
copy.addEventListener("click", async () => {
  try {
    await navigator.clipboard.writeText(document.getElementById("brew").textContent);
    copy.textContent = "Copied";
  } catch {
    getSelection().selectAllChildren(document.getElementById("brew"));
    copy.textContent = "Press ⌘C";
  }
  setTimeout(() => { copy.textContent = "Copy"; }, 2000);
});
