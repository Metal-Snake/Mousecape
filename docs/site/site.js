// "Try one on": shows the chosen cape's arrow as the pointer on this page.

const svg = (body) => "data:image/svg+xml," + encodeURIComponent(
  `<svg xmlns="http://www.w3.org/2000/svg" width="280" height="280" viewBox="0 0 28 28">${body}</svg>`);

// Sizes and hot spots (where a click lands) in points, as in a cape file.
const capes = {
  caped: { name: "Caped", width: 28, height: 28, hotSpot: [3, 3], source: svg(
    `<path d="M8.5 14.5C13 13 15 16.500 18.500 16S24 18 26.500 17.500C25 21 25.500 23 23 26.500C21 24.500 18.500 26.500 16.500 24.500S11 25 8 22Z" fill="#e3262b" stroke="#fff" stroke-width="1.300" stroke-linejoin="round"/>
     <path d="M3 3V20.500L7.500 16.500H15.500Z" fill="#1d6be0" stroke="#fff" stroke-width="1.700" stroke-linejoin="round"/>`) },
  boots: { name: "Boots", width: 26, height: 28, hotSpot: [3, 3], source: svg(
    `<path d="M3.200 3.200L18.500 12.500L12.500 14.500L17.500 21.500L13 24.500L8.500 17.500L4.500 21.500Z" fill="#ffc91f" stroke="#13213b" stroke-width="2.200" stroke-linejoin="round"/>`) },
  svanslos: { name: "Svanslös", width: 20, height: 24, hotSpot: [4, 4], source: "site/svanslos-arrow.png" },
};

const root = document.documentElement;
const form = document.getElementById("demo");
const size = document.getElementById("size");
const left = document.getElementById("left");
const stage = document.getElementById("stage");
const preview = document.getElementById("preview");
const note = document.getElementById("stage-note");
const canHover = matchMedia("(hover: hover)").matches;

const images = {};
function load(id) {
  images[id] ??= new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => resolve(image);
    image.onerror = reject;
    image.src = capes[id].source;
  });
  return images[id];
}

/** The arrow as a PNG at `density` pixels per CSS pixel, mirrored for left-handed use. */
function draw(image, width, height, density, mirrored) {
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(width * density);
  canvas.height = Math.round(height * density);
  const context = canvas.getContext("2d");
  if (mirrored) { context.translate(canvas.width, 0); context.scale(-1, 1); }
  context.imageSmoothingQuality = "high";
  // Boots is narrower than its square drawing, so keep the image's own proportions.
  const drawnWidth = canvas.height * image.width / image.height;
  context.drawImage(image, 0, 0, drawnWidth, canvas.height);
  return canvas.toDataURL();
}

let latest = 0;
async function wear() {
  const request = ++latest;
  const id = form.elements.cape.value;
  const scale = Number(size.value);
  document.getElementById("size-value").textContent = `${scale}x`;
  stage.querySelectorAll(".hit").forEach((hit) => hit.remove());
  if (id === "none") {
    root.classList.remove("wearing");
    preview.hidden = true;
    note.textContent = "Pick a cape first";
    return;
  }
  const cape = capes[id];
  const image = await load(id);
  if (request !== latest) return;       // another choice was made while loading

  const width = Math.round(cape.width * scale), height = Math.round(cape.height * scale);
  const x = Math.round(cape.hotSpot[0] * scale), y = Math.round(cape.hotSpot[1] * scale);
  const hotX = left.checked ? width - x - 1 : x;
  const [normal, sharp] = [1, 2].map((density) => draw(image, width, height, density, left.checked));
  // Browsers that don't take image-set for cursors get the plain image.
  const sets = [`image-set(url("${normal}") 1x, url("${sharp}") 2x)`, `-webkit-image-set(url("${normal}") 1x, url("${sharp}") 2x)`];
  const picture = sets.find((set) => CSS.supports("cursor", `${set} 0 0, auto`)) ?? `url("${normal}")`;
  root.style.setProperty("--cursor", `${picture} ${hotX} ${y}, auto`);
  root.classList.add("wearing");

  preview.src = draw(image, cape.width, cape.height, 12, left.checked);
  preview.alt = `The arrow of ${cape.name}${left.checked ? ", mirrored" : ""}, enlarged`;
  preview.hidden = false;
  note.textContent = canHover ? "Click here to see where the tip lands" : `${cape.name}, enlarged`;
}

form.addEventListener("input", wear);
form.addEventListener("submit", (event) => event.preventDefault());

document.getElementById("quick-try").addEventListener("click", () => {
  if (form.elements.cape.value === "none") form.elements.cape.value = "caped";
  wear();
});

// A click marks its spot: the arrow's tip, also when mirrored.
stage.addEventListener("click", (event) => {
  if (!canHover || !root.classList.contains("wearing")) return;
  const box = stage.getBoundingClientRect();
  const hit = document.createElement("span");
  hit.className = "hit";
  hit.style.left = `${event.clientX - box.left}px`;
  hit.style.top = `${event.clientY - box.top}px`;
  stage.append(hit);
  const hits = stage.querySelectorAll(".hit");
  if (hits.length > 8) hits[0].remove();
});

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

wear();     // browsers may restore the form after a reload
