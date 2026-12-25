"use strict";
const $ = (id) => document.getElementById(id);
const LIMITE = 4 * 60 * 1000;
const NOMES = { linux: "Linux", windows: "Windows", desligado: "Sem resposta" };
const CONFIRMAR = {
  windows: ["Reiniciar no Windows?", "O que estiver aberto no maegor será fechado. Para voltar ao Linux, use Reiniciar no Linux.", "Reiniciar no Windows"],
  reiniciar: ["Reiniciar no Linux?", "O que estiver aberto no maegor será fechado. Ele volta com a tela bloqueada, e você digita a senha pelo stream.", "Reiniciar no Linux"],
  desligar: ["Desligar o maegor?", "O que estiver aberto será fechado. Ligar de novo daqui depende do Wake on LAN e de estar na mesma rede, ou do ESP32 ligado na tomada de lá.", "Desligar"],
};
const ESPERA = { ligar: "Ligando…", desligar: "Desligando…", reiniciar: "Reiniciando no Linux…", windows: "Reiniciando no Windows…" };

let estado = null;
let pendente = null; // { acao, alvo, inicio, caiu, tentarEm }
let enviando = false;

function aviso(texto) { $("aviso").textContent = texto; }

function campo(id, texto, classe) { $(id).textContent = texto; $(id).className = classe || ""; }

function conferirPendente() {
  if (!pendente || enviando) return; // um pedido por vez
  const ligado = estado.sistema !== "desligado";
  if (!ligado) pendente.caiu = true;
  // O maegor sempre liga no Linux. Se o pedido era Windows, reinicia assim que ele aceitar.
  const noMeio = pendente.alvo === "windows" && estado.sistema === "linux";
  const agora = Date.now();
  const venceu = agora - pendente.inicio > LIMITE;
  if (noMeio && estado.energia_pronta && !venceu) {
    if (agora >= (pendente.tentarEm || 0)) agir("windows-apos-ligar");
    return;
  }
  if (noMeio && venceu) {
    aviso("Ligou no Linux, mas não consegui trocar para o Windows. Tente Reiniciar no Windows.");
    pendente = null;
    return;
  }
  const pronto = pendente.acao === "desligar" ? !ligado
    : pendente.acao === "ligar" ? ligado && !noMeio
    : pendente.caiu && ligado;
  if (pronto) pendente = null;
  else if (venceu) {
    aviso(pendente.acao === "desligar" ? "O maegor ainda responde depois de 4 minutos." : "O maegor não voltou em 4 minutos.");
    pendente = null;
  }
}

function resumo() {
  const s = estado;
  if (pendente?.alvo === "windows") return ["Ligando no Windows…", "Ele passa pelo Linux antes e reinicia sozinho. Deixe esta página aberta."];
  if (pendente) return [ESPERA[pendente.acao], "Isso pode levar alguns minutos. Esta página atualiza sozinha."];
  if (s.sistema === "desligado") return ["Desligado ou fora da rede", s.pode_ligar
    ? "Não respondeu pelo Tailscale. Escolha em qual sistema ligar."
    : "Não respondeu pelo Tailscale. Ligar daqui só funciona na mesma rede do maegor."];
  const onde = `Ligado no ${NOMES[s.sistema]}`;
  if (s.transmitindo) return [onde, "O stream está aberto neste notebook."];
  if (s.sunshine === "ocupado") return [onde, "O Sunshine já tem uma sessão aberta. Conectar retoma essa sessão."];
  if (s.sunshine) return [onde, "O Sunshine está pronto para conectar."];
  return [onde, "O Sunshine não respondeu. Se o maegor acabou de ligar, ele pode estar na tela de login."];
}

function pintar() {
  const s = estado;
  const [titulo, detalhe] = resumo();
  if ($("titulo").textContent !== titulo) $("titulo").textContent = titulo;
  if ($("detalhe").textContent !== detalhe) $("detalhe").textContent = detalhe;
  document.title = `${titulo} · maegor`;

  const off = s.sistema === "desligado";
  const p = $("principal");
  p.textContent = off ? "Ligar no Linux" : `Conectar no ${NOMES[s.sistema]}`;
  p.dataset.acao = off ? "ligar" : "conectar";
  p.disabled = enviando || !!pendente || (off ? !s.pode_ligar : !s.sunshine || s.transmitindo);
  $("ligar-windows").hidden = !off;
  $("ligar-windows").disabled = p.disabled;
  $("acender").hidden = s.sistema !== "linux";
  $("acender").disabled = enviando || !!pendente;
  for (const b of document.querySelectorAll("li button")) b.disabled = enviando || !!pendente || !s.energia_pronta;

  campo("d-sistema", NOMES[s.sistema]);
  campo("d-sunshine", s.sunshine === "livre" ? "Pronto" : s.sunshine ? "Em uso" : "Sem resposta", s.sunshine ? "ok" : "aviso");
  campo("d-rede", s.mesma_rede ? "Mesma rede do maegor" : "Fora de casa");
  campo("d-energia", s.energia_pronta ? "Liberado" : s.sistema === "linux" ? "Falta instalar no maegor" : "Indisponível agora", s.energia_pronta ? "ok" : "aviso");
}

async function atualizar() {
  try {
    const r = await fetch("/api/estado", { signal: AbortSignal.timeout(15000) });
    if (!r.ok) throw new Error();
    estado = await r.json();
    conferirPendente();
    pintar();
  } catch {
    $("titulo").textContent = "Painel sem resposta";
    $("detalhe").textContent = "O serviço local parou. Rode: systemctl --user restart longe-web";
    for (const b of document.querySelectorAll("main button")) b.disabled = true;
  }
}

async function agir(acao, alvo) {
  aviso("");
  const anterior = pendente;
  // Logo após o boot o Linux pode recusar por alguns segundos.
  const repetir = () => { pendente = { ...anterior, tentarEm: Date.now() + 10000 }; };
  const troca = acao === "windows-apos-ligar";
  enviando = true;
  pintar();
  try {
    const r = await fetch(`/api/${acao}`, { method: "POST", signal: AbortSignal.timeout(60000) });
    const corpo = await r.json();
    if (!r.ok && troca && r.status !== 412) repetir();
    else if (!r.ok) { pendente = null; aviso(corpo.erro); }
    else if (acao !== "conectar" && acao !== "acender-telas") pendente = { acao: troca ? "windows" : acao, alvo, inicio: Date.now(), caiu: false };
  } catch {
    if (troca) repetir();
    else aviso("O painel não respondeu ao pedido.");
  }
  enviando = false;
  await atualizar();
}

$("principal").addEventListener("click", (e) => agir(e.currentTarget.dataset.acao));
$("ligar-windows").addEventListener("click", () => agir("ligar", "windows"));

$("acender").addEventListener("click", () => agir("acender-telas"));

let escolhida = null;
for (const b of document.querySelectorAll("li button")) {
  b.addEventListener("click", () => {
    escolhida = b.dataset.acao;
    [$("c-titulo").textContent, $("c-texto").textContent, $("c-sim").textContent] = CONFIRMAR[escolhida];
    $("confirma").returnValue = "";
    $("confirma").showModal();
  });
}
$("confirma").addEventListener("close", () => { if ($("confirma").returnValue === "sim") agir(escolhida); });

(async function ciclo() {
  if (!document.hidden || pendente) await atualizar();
  setTimeout(ciclo, 4000);
})();
