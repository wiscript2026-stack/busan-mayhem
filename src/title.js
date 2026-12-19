import { randomGenerator } from "./math.js";

// Hand-lettered title. The same seed keeps the distressed edges stable on resize.
const glyphs = {
  B: "M2 0H69Q96 0 96 23V42Q96 55 82 59Q98 63 98 77V96Q98 120 70 120H2ZM37 23V48H52Q60 48 60 41V30Q60 23 52 23ZM37 70V97H53Q61 97 61 90V77Q61 70 53 70Z",
  U: "M2 0H38V88Q38 97 47 97H53Q62 97 62 88V0H98V96Q98 121 70 121H30Q2 121 2 96Z",
  S: "M98 41H61V29Q61 22 53 22H45Q38 22 38 28V35Q38 40 46 43L78 55Q98 62 98 79V97Q98 121 71 121H28Q2 121 2 99V80H39V92Q39 99 46 99H54Q62 99 62 92V85Q62 79 54 76L22 64Q2 57 2 41V22Q2 -1 30 -1H71Q98 -1 98 21Z",
  A: "M-3 120 20 0H80L103 120H66L63 100H37L34 120ZM40 77H60L51 22H49Z",
  N: "M2 120V0H40L67 63 65 0H98V120H61L33 57 35 120Z",
  M: "M2 120V0H48L62 61 76 0H122V120H90L91 57 76 120H48L33 57 34 120Z",
  Y: "M-2 0H36L51 45 66 0H103L69 78V120H33V78Z",
  H: "M2 0H38V45H62V0H98V120H62V72H38V120H2Z",
  E: "M2 0H92V25H38V46H86V70H38V95H93V120H2Z"
};

function drawTitle() {
  const c = document.querySelector("#wordmark").getContext("2d");
  const rand = randomGenerator(9);
  const amber = c.createLinearGradient(0, 480, 0, 870);
  amber.addColorStop(0, "#ffde26");
  amber.addColorStop(1, "#ffb708");
  for (const [word, x, y, sx, sy, fill] of [
    ["BUSAN", 169, 25, 2.48, 3.55, "#fffdf6"],
    ["MAYHEM", 84, 472, 2.3, 3.35, amber]
  ]) {
    let pos = 0;
    c.fillStyle = fill;
    for (const letter of word) {
      c.save();
      c.transform(sx, 0, -.19 * sy, sy, x + pos * sx, y);
      c.fill(new Path2D(glyphs[letter]), "evenodd");
      c.restore();
      pos += (letter === "M" ? 124 : letter === "E" ? 93 : 100) + 4;
    }
  }
  c.globalCompositeOperation = "destination-out";
  c.fillStyle = "#000";
  for (let i = 0; i < 14000; i++) {
    const x = rand() * 1640, y = rand() * 910;
    const w = rand() ** 5 * 6 + .6, h = w * (.4 + rand());
    c.globalAlpha = .2 + rand() * .75;
    c.beginPath();
    c.moveTo(x, y);
    c.lineTo(x + w, y - h * .3);
    c.lineTo(x + w * .6, y + h * .85);
    c.lineTo(x - w * .3, y + h);
    c.fill();
  }
  c.globalAlpha = 1;
  for (let i = 0; i < 240; i++) {
    const x = rand() * 1700, y = rand() * 910, len = 6 + rand() ** 6 * 120;
    c.beginPath();
    c.moveTo(x, y);
    c.lineTo(x - len, y + len * .14);
    c.lineTo(x - len * .7, y + len * .11 + rand() * 5);
    c.fill();
  }
}

export function setupTitle() {
  drawTitle();
  const canvas = document.querySelector("#embers");
  const c = canvas.getContext("2d");
  const menu = document.querySelector("#title");
  const sparks = Array.from({length: 90}, () => ({
    x: Math.random(), y: Math.random(), size: .5 + Math.random() ** 3 * 2.7, speed: 12 + Math.random() * 46
  }));
  let prev = 0;
  function animate(ms) {
    requestAnimationFrame(animate);
    if (menu.hidden || ms - prev < 31) return;
    const dt = Math.min(.1, (ms - prev) / 1000);
    prev = ms;
    if (canvas.width !== innerWidth || canvas.height !== innerHeight) {
      canvas.width = innerWidth;
      canvas.height = innerHeight;
    }
    c.clearRect(0, 0, canvas.width, canvas.height);
    c.shadowColor = "#f40";
    c.shadowBlur = 7;
    for (const s of sparks) {
      s.y -= dt * s.speed / canvas.height;
      s.x += dt * (s.speed + 12 * Math.sin(ms * .002 + s.speed)) / canvas.width;
      if (s.y < 0 || s.x > 1) { s.x = Math.random() * .95; s.y = 1; }
      const x = s.x * canvas.width, y = s.y * canvas.height;
      c.globalAlpha = Math.min(1, s.y * 4) * (.6 + .35 * Math.sin(s.speed + ms * .003));
      c.fillStyle = s.size < 1 ? "#ffa22e" : "#ffce5b";
      c.beginPath();
      c.ellipse(x, y, s.size * 1.6, s.size * .56, -.73, 0, Math.PI * 2);
      c.fill();
    }
  }
  if (!matchMedia("(prefers-reduced-motion: reduce)").matches) requestAnimationFrame(animate);
}
