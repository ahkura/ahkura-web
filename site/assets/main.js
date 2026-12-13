// ====== CONFIGURACIÓN ======
// Número de WhatsApp con lada de país, sin + ni espacios (ej. 5219981234567)
const WHATSAPP = "529981070457";
const MENSAJE = "Hola AHKURA, me interesa un proyecto para mi negocio.";
// ===========================

// Celular: abre la app directo. Computadora: abre WhatsApp Web directo (sin página intermedia).
const esMovil = /Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent);
const waUrl = (esMovil ? "https://api.whatsapp.com/send" : "https://web.whatsapp.com/send")
  + `?phone=${WHATSAPP}&text=${encodeURIComponent(MENSAJE)}`;
document.querySelectorAll(".js-wa").forEach(a => {
  a.href = waUrl; a.target = "_blank"; a.rel = "noopener";
});
document.getElementById("y").textContent = new Date().getFullYear();

// Fondo: red de puntos conectados
const c = document.getElementById("grid");
const ctx = c.getContext("2d");
let W, H, pts = [];
const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;

function resize() {
  W = c.width = innerWidth * devicePixelRatio;
  H = c.height = innerHeight * devicePixelRatio;
  const n = Math.min(90, Math.floor((innerWidth * innerHeight) / 16000));
  pts = Array.from({ length: n }, () => ({
    x: Math.random() * W, y: Math.random() * H,
    vx: (Math.random() - .5) * .3 * devicePixelRatio,
    vy: (Math.random() - .5) * .3 * devicePixelRatio
  }));
}
function draw() {
  ctx.clearRect(0, 0, W, H);
  const max = 140 * devicePixelRatio;
  for (const p of pts) {
    p.x += p.vx; p.y += p.vy;
    if (p.x < 0 || p.x > W) p.vx *= -1;
    if (p.y < 0 || p.y > H) p.vy *= -1;
  }
  for (let i = 0; i < pts.length; i++) {
    for (let j = i + 1; j < pts.length; j++) {
      const dx = pts[i].x - pts[j].x, dy = pts[i].y - pts[j].y;
      const d = Math.hypot(dx, dy);
      if (d < max) {
        ctx.strokeStyle = `rgba(56,189,248,${(1 - d / max) * .25})`;
        ctx.lineWidth = devicePixelRatio;
        ctx.beginPath(); ctx.moveTo(pts[i].x, pts[i].y); ctx.lineTo(pts[j].x, pts[j].y); ctx.stroke();
      }
    }
    ctx.fillStyle = "rgba(125,211,252,.7)";
    ctx.beginPath(); ctx.arc(pts[i].x, pts[i].y, 1.6 * devicePixelRatio, 0, 7); ctx.fill();
  }
  if (!reduce) requestAnimationFrame(draw);
}
addEventListener("resize", resize);
resize(); draw();

// Demo de conversación con asistente IA
const chat = document.getElementById("chat");
const guion = [
  ["u", "Hola, ¿tienen mesa para 4 este sábado a las 8?"],
  ["b", "¡Hola! Sí, el sábado a las 8:00 pm tengo disponible terraza o interior. ¿Cuál prefieres?"],
  ["u", "Terraza 🙌"],
  ["b", "Listo ✅ Mesa para 4 en terraza, sábado 8:00 pm. ¿A nombre de quién?"],
  ["u", "Mariana López"],
  ["b", "Confirmado, Mariana. Te mandé recordatorio y ubicación. ¡Los esperamos! 🍽️"]
];
function burbuja(q, t) {
  const d = document.createElement("div");
  d.className = "msg " + q;
  d.innerHTML = (q === "b" ? "<small>Asistente IA</small>" : "") + t;
  chat.appendChild(d);
  while (chat.children.length > 7) chat.removeChild(chat.firstChild);
}
async function correrDemo() {
  const esperar = ms => new Promise(r => setTimeout(r, ms));
  while (true) {
    chat.innerHTML = "";
    for (const [q, t] of guion) {
      if (q === "b") {
        const ty = document.createElement("div");
        ty.className = "typing"; ty.innerHTML = "<i></i><i></i><i></i>";
        chat.appendChild(ty); await esperar(1100); ty.remove();
      } else { await esperar(900); }
      burbuja(q, t);
      await esperar(700);
    }
    await esperar(4000);
  }
}
if (chat) {
  if (reduce) guion.forEach(([q, t]) => burbuja(q, t));
  else new IntersectionObserver((e, o) => { if (e[0].isIntersecting) { correrDemo(); o.disconnect(); } }).observe(chat);
}

// ====== Asistente IA (Lambda + Amazon Bedrock) ======
(() => {
  const URL_IA = window.AHKURA_ASISTENTE_URL;
  if (!URL_IA) return;                       // sin backend publicado: no se muestra
  const $ = id => document.getElementById(id);
  const btn = $("iaBtn"), panel = $("iaPanel"), msgs = $("iaMsgs"), form = $("iaForm"), input = $("iaInput"), sug = $("iaSug");
  const historial = [];
  btn.hidden = false;

  const esc = t => t.replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const enlazar = t => esc(t)
    .replace(/https?:\/\/[^\s)]+/g, u => `<a href="${u}" target="_blank" rel="noopener">${/wa\.me|whatsapp/.test(u) ? "Escribir por WhatsApp" : u}</a>`)
    .replace(/\*\*(.+?)\*\*/g, "<b>$1</b>");

  function burbujaIA(quien, texto) {
    const d = document.createElement("div");
    d.className = "msg " + (quien === "u" ? "u" : "b");
    d.innerHTML = (quien === "u" ? "" : "<small>Asistente IA</small>") + (quien === "u" ? esc(texto) : enlazar(texto));
    msgs.appendChild(d); msgs.scrollTop = msgs.scrollHeight;
    return d;
  }
  function abrir() {
    panel.hidden = false; btn.hidden = true;
    if (!msgs.children.length) burbujaIA("b", "¡Hola! 👋 Soy el asistente IA de AHKURA. Pregúntame sobre sitios web, asistentes con IA o sistemas para tu negocio.");
    setTimeout(() => input.focus(), 50);
  }
  btn.onclick = abrir;
  $("iaCerrar").onclick = () => { panel.hidden = true; btn.hidden = false; };

  async function enviar(texto) {
    texto = texto.trim(); if (!texto) return;
    sug.hidden = true; input.value = ""; input.disabled = true;
    burbujaIA("u", texto); historial.push({ rol: "usuario", texto });
    const ty = document.createElement("div"); ty.className = "typing"; ty.innerHTML = "<i></i><i></i><i></i>";
    msgs.appendChild(ty); msgs.scrollTop = msgs.scrollHeight;
    let resp;
    try {
      const r = await fetch(URL_IA, { method: "POST", headers: { "content-type": "application/json" },
        body: JSON.stringify({ mensajes: historial.slice(-10) }) });
      resp = (await r.json()).respuesta;
    } catch { /* red */ }
    ty.remove();
    resp = resp || "No pude conectarme. Escríbenos por WhatsApp: " + waUrl;
    burbujaIA("b", resp); historial.push({ rol: "asistente", texto: resp });
    input.disabled = false; input.focus();
  }
  form.onsubmit = e => { e.preventDefault(); enviar(input.value); };
  sug.querySelectorAll("button").forEach(b => b.onclick = () => enviar(b.textContent));
})();
