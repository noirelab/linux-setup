const pptxgen = require("pptxgenjs");
const { applyTheme } = require("/home/noirelab/.claude/skills/synced/fcfa9261-0073-49cb-8312-19eea68f0c58_391f3767-a35d-4280-81a1-363cd861a8e6/pptx/scripts/apply_theme.js");

const OUT = process.argv[2];
const THEME = {
  name: "ABIGS Agro",
  headFontFace: "Cambria",
  bodyFontFace: "Calibri",
  colors: {
    dk1: "1D2521", lt1: "FFFFFF", dk2: "1F4D3A", lt2: "EEF3EF",
    accent1: "2F6B4F", accent2: "B07A12", accent3: "A23B32", accent4: "2C5D8A",
    accent5: "97BC62", accent6: "5B665F", hlink: "2C5D8A", folHlink: "6D2E46",
  },
};

const pres = new pptxgen();
pres.layout = "LAYOUT_16x9"; // 10 x 5.625
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
pres.title = "F4 Envio ao ERP";
const C = pres.SchemeColor;
const GREEN = C.accent1, AMBER = C.accent2, RED = C.accent3, BLUE = C.accent4, MUTED = C.accent6;

pres.defineSlideMaster({
  title: "DARK",
  background: { color: C.text2 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 1.5, w: 8.8, h: 1.3, fontSize: 40, bold: true, color: C.background1, valign: "bottom" }, text: "" } },
    { placeholder: { options: { name: "body", type: "body", x: 0.6, y: 2.95, w: 8.8, h: 1.2, fontSize: 18, color: C.background2, valign: "top" }, text: "" } },
  ],
});
pres.defineSlideMaster({
  title: "CONTENT",
  background: { color: C.background1 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.5, y: 0.3, w: 9, h: 0.75, fontSize: 32, bold: true, color: C.text2, valign: "middle", margin: 0 }, text: "" } },
    { text: { text: "ABIGS IA · F4 Envio ao ERP", options: { x: 0.5, y: 5.2, w: 5, h: 0.3, fontSize: 10, color: MUTED, margin: 0 } } },
  ],
  slideNumber: { x: 9.1, y: 5.2, w: 0.4, h: 0.3, fontSize: 10, color: MUTED },
});

function box(slide, name, x, y, w, h, color, title, sub, opts = {}) {
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, {
    objectName: name, x, y, w, h, rectRadius: 0.08,
    fill: { color, transparency: opts.solid ? 0 : 85 },
    line: { color, width: opts.strong ? 2 : 1 },
  });
  const runs = [{ text: title, options: { bold: true, fontSize: opts.size || 14, color: opts.solid ? C.background1 : color, breakLine: !!sub } }];
  if (sub) runs.push({ text: sub, options: { fontSize: 11, color: opts.solid ? C.background1 : C.text1 } });
  slide.addText(runs, { x, y, w, h, align: "center", valign: "middle", margin: 0.05, isTextBox: true, objectName: name + " texto" });
}
function arrow(slide, x1, y1, x2, y2, color = MUTED, dash) {
  slide.addShape(pres.shapes.LINE, {
    x: Math.min(x1, x2), y: Math.min(y1, y2), w: Math.abs(x2 - x1), h: Math.abs(y2 - y1),
    flipH: x2 < x1, flipV: y2 < y1,
    line: { color, width: 1.75, endArrowType: dash ? undefined : "triangle", dashType: dash || "solid" },
  });
}
function label(slide, text, x, y, color, w = 0.5) {
  slide.addText(text, { x, y, w, h: 0.25, fontSize: 10, bold: true, color, margin: 0, isTextBox: true });
}

(async () => {
  // 1. Capa
  pres.addSection({ title: "Abertura" });
  let s = pres.addSlide({ masterName: "DARK", sectionTitle: "Abertura" });
  s.addText("Envio das notas ao ERP", { placeholder: "title" });
  s.addText("Tarefa F4 · a nota conferida pela IA agora chega ao ERP e volta com o número do registro", { placeholder: "body" });
  s.addNotes("A F4 fecha o ciclo: depois que a IA lê e confere a nota, ela entrega ao ERP, recebe o número do registro e confirma. Tudo testado num ERP de teste; nada foi para produção.");

  // 2. Onde entra
  pres.addSection({ title: "O que foi feito" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "O que foi feito" });
  s.addText("Onde a F4 entra", { placeholder: "title" });
  const steps = [
    ["Nota fiscal", "XML ou PDF", MUTED], ["IA lê", "F2", MUTED], ["Conferência", "F3", MUTED],
    ["Envio ao ERP", "F4 (nova)", GREEN], ["ERP registra", "devolve o nº", BLUE],
  ];
  steps.forEach(([t, sub, col], i) => {
    const x = 0.5 + i * 1.86;
    box(s, "Etapa " + (i + 1), x, 2.0, 1.56, 1.2, col, t, sub, { strong: i === 3, solid: i === 3 });
    if (i < 4) arrow(s, x + 1.58, 2.6, x + 1.84, 2.6);
  });
  s.addText("Faltava a última ponte: levar a nota conferida até o sistema de gestão.", { x: 0.5, y: 3.9, w: 9, h: 0.4, fontSize: 16, color: C.text1, margin: 0, isTextBox: true });
  s.addNotes("F2 e F3 já liam e conferiam a nota. A F4 é a ponte nova até o ERP. O código antigo apontava para um endereço que não existe no ERP real; foi reescrito seguindo o manual da API (Swagger).");

  // 3. Como decide
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "O que foi feito" });
  s.addText("Como o envio decide", { placeholder: "title" });
  const main = [
    ["Aprovada?", AMBER], ["Já está no ERP?", AMBER], ["Fornecedor cadastrado?", AMBER],
    ["Envia ao ERP", GREEN], ["ERP confirmou?", AMBER], ["Guarda o nº", GREEN],
  ];
  const W = 1.25, G = 0.3, Y = 1.55, H = 0.95;
  main.forEach(([t, col], i) => {
    const x = 0.5 + i * (W + G);
    box(s, "Passo " + (i + 1), x, Y, W, H, col, t, null, { size: 13, solid: i === 5, strong: i === 3 });
    if (i < 5) arrow(s, x + W + 0.02, Y + H / 2, x + W + G - 0.02, Y + H / 2);
  });
  label(s, "sim", 0.5 + 1 * (W + G) - 0.27, Y + 0.12, GREEN);
  label(s, "não", 0.5 + 2 * (W + G) - 0.27, Y + 0.12, GREEN);
  label(s, "sim", 0.5 + 3 * (W + G) - 0.27, Y + 0.12, GREEN);
  label(s, "sim", 0.5 + 5 * (W + G) - 0.27, Y + 0.12, GREEN);
  const exits = [
    [0, "não", "Para: falta conferir", RED],
    [1, "sim", "Devolve o nº que já existe", BLUE],
    [2, "não", "Para: pede cadastro", RED],
    [4, "não", "Avisa: conferir antes de reenviar", RED],
  ];
  exits.forEach(([i, lab, t, col]) => {
    const x = 0.5 + i * (W + G);
    arrow(s, x + W / 2, Y + H + 0.02, x + W / 2, 3.25);
    label(s, lab, x + W / 2 + 0.06, Y + H + 0.15, col);
    box(s, "Saída " + (i + 1), x - 0.05, 3.3, W + 0.1, 0.95, col, t, null, { size: 12 });
  });
  s.addText("Reenviar depois de uma queda não duplica: o ERP é consultado pela chave de acesso.", { x: 0.5, y: 4.55, w: 9, h: 0.4, fontSize: 14, color: C.text1, margin: 0, isTextBox: true });
  s.addNotes("Cada nota passa por quatro checagens. Se alguma falha, o sistema para e diz o motivo, sem mandar nada pela metade. A consulta pela chave de acesso é o que deixa reenviar com segurança depois de uma falha de rede.");

  // 4. Ambiente de teste
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "O que foi feito" });
  s.addText("Só no ERP de teste", { placeholder: "title" });
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { objectName: "Máquina local", x: 0.5, y: 1.35, w: 5.6, h: 2.75, rectRadius: 0.1, fill: { color: C.background2 }, line: { color: MUTED, width: 1, dashType: "dash" } });
  s.addText("NO COMPUTADOR", { x: 0.7, y: 1.45, w: 3, h: 0.3, fontSize: 10, bold: true, color: MUTED, margin: 0, isTextBox: true });
  box(s, "Nosso sistema", 0.8, 2.05, 2.1, 1.0, C.text1, "Nosso sistema", "envia a nota");
  box(s, "ERP falso", 3.7, 2.05, 2.1, 1.0, GREEN, "ERP falso", "responde igual ao real", { strong: true });
  arrow(s, 2.92, 2.55, 3.68, 2.55, GREEN);
  box(s, "ERP produção", 6.9, 2.05, 2.6, 1.0, RED, "ERP de produção", "dados reais da empresa");
  arrow(s, 1.85, 3.07, 1.85, 3.75, RED, "dash");
  arrow(s, 1.85, 3.75, 7.95, 3.75, RED, "dash");
  s.addShape(pres.shapes.LINE, { objectName: "Bloqueio 1", x: 8.0, y: 3.55, w: 0.4, h: 0.4, line: { color: RED, width: 3 } });
  s.addShape(pres.shapes.LINE, { objectName: "Bloqueio 2", x: 8.0, y: 3.55, w: 0.4, h: 0.4, flipH: true, line: { color: RED, width: 3 } });
  s.addText("bloqueado", { x: 8.5, y: 3.6, w: 1.0, h: 0.3, fontSize: 11, bold: true, color: RED, margin: 0, isTextBox: true });
  s.addText("Apontar para um ERP de verdade faz a API se recusar a subir.", { x: 0.5, y: 4.45, w: 9, h: 0.4, fontSize: 16, color: C.text1, margin: 0, isTextBox: true });
  s.addNotes("O servidor documentado é a produção da ABIGS. Para não criar lançamento real, foi feito um ERP falso que roda na máquina e responde igual ao real. A trava está no código: qualquer endereço que não seja local é recusado. Liberar homologação depois é um PR que muda essa trava.");

  // 5. Números
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "O que foi feito" });
  s.addText("Resultado", { placeholder: "title" });
  const stats = [["33", "testes da F4 passando", GREEN], ["0", "notas na produção", BLUE], ["6", "bugs achados na revisão e corrigidos", AMBER]];
  stats.forEach(([n, t, col], i) => {
    const x = 0.5 + i * 3.1;
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { objectName: "Número " + (i + 1), x, y: 1.6, w: 2.8, h: 2.4, rectRadius: 0.1, fill: { color: col, transparency: 88 }, line: { color: col, width: 1 } });
    s.addText(n, { x, y: 1.8, w: 2.8, h: 1.2, fontSize: 66, bold: true, color: col, align: "center", valign: "middle", margin: 0, isTextBox: true });
    s.addText(t, { x: x + 0.2, y: 3.05, w: 2.4, h: 0.75, fontSize: 15, color: C.text1, align: "center", valign: "top", margin: 0, isTextBox: true });
  });
  s.addNotes("33 testes cobrem sucesso, reenvio, nota não aprovada, fornecedor sem cadastro, recusa do ERP, senha errada, valor inválido e a trava de endereço. A revisão de código achou 6 bugs, todos corrigidos com teste, entre eles um arredondamento silencioso de valor.");

  // 6. Limitação
  pres.addSection({ title: "Pendências" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Pendências" });
  s.addText("Limite: envio duplo ao mesmo tempo", { placeholder: "title" });
  box(s, "Pessoa A", 0.5, 1.45, 1.3, 0.55, BLUE, "Pessoa A", null, { size: 13 });
  box(s, "Pessoa B", 0.5, 3.15, 1.3, 0.55, AMBER, "Pessoa B", null, { size: 13 });
  s.addShape(pres.shapes.LINE, { x: 1.9, y: 1.72, w: 5.0, h: 0, line: { color: C.background2, width: 2 } });
  s.addShape(pres.shapes.LINE, { x: 1.9, y: 3.42, w: 5.0, h: 0, line: { color: C.background2, width: 2 } });
  const events = [[2.5, 1.72, "1. Já existe? Não", BLUE], [3.9, 3.42, "2. Já existe? Não", AMBER], [5.0, 1.72, "3. Envia", BLUE], [6.3, 3.42, "4. Envia", AMBER]];
  events.forEach(([x, y, t, col], i) => {
    s.addShape(pres.shapes.OVAL, { objectName: "Evento " + (i + 1), x: x - 0.1, y: y - 0.1, w: 0.2, h: 0.2, fill: { color: col }, line: { color: col } });
    s.addText(t, { x: x - 0.8, y: y + 0.15, w: 1.6, h: 0.3, fontSize: 12, color: C.text1, align: "center", margin: 0, isTextBox: true });
  });
  box(s, "Duas notas", 7.4, 2.15, 2.1, 0.85, RED, "ERP: 2 notas iguais", null, { size: 13 });
  arrow(s, 5.15, 1.8, 7.38, 2.4);
  arrow(s, 6.45, 3.34, 7.38, 2.8);
  s.addText("Quem resolve é o ERP: recusar chave de acesso repetida. Precisa confirmar.", { x: 0.5, y: 4.45, w: 9, h: 0.4, fontSize: 16, color: C.text1, margin: 0, isTextBox: true });
  s.addNotes("Antes de enviar, o sistema pergunta se o ERP já tem a nota. Se duas pessoas enviarem a mesma nota no mesmo instante, as duas perguntas chegam antes de qualquer envio. Hoje o risco é baixo: não há botão de envio e só existe o ERP de teste. A pergunta para o responsável pelo ERP é se ele recusa chave de acesso repetida.");

  // 7. Decisões
  s = pres.addSlide({ masterName: "DARK", sectionTitle: "Pendências" });
  s.addText("Para decidir hoje", { x: 0.6, y: 0.4, w: 8.8, h: 0.8, fontSize: 36, bold: true, color: C.background1, margin: 0, isTextBox: true, fontFace: THEME.headFontFace });
  const qs = [
    "Filial, tipo de documento e operação: de onde vêm?",
    "Produto de cada item: como achar no ERP?",
    "Existe homologação com usuário de teste?",
    "Fornecedor novo: espera cadastro ou vai para revisão?",
    "O ERP recusa chave de acesso repetida?",
  ];
  qs.forEach((q, i) => {
    const y = 1.45 + i * 0.75;
    s.addShape(pres.shapes.OVAL, { objectName: "Pergunta " + (i + 1), x: 0.6, y, w: 0.5, h: 0.5, fill: { color: C.accent5 }, line: { color: C.accent5 } });
    s.addText(String(i + 1), { x: 0.6, y, w: 0.5, h: 0.5, fontSize: 16, bold: true, color: C.text2, align: "center", valign: "middle", margin: 0, isTextBox: true });
    s.addText(q, { x: 1.3, y, w: 8.1, h: 0.5, fontSize: 18, color: C.background1, valign: "middle", margin: 0, isTextBox: true });
  });
  s.addNotes("Nenhuma dessas é técnica. As três primeiras destravam o teste com o ERP real; a quarta define o caminho de exceção; a quinta decide se o envio simultâneo é um problema real.");

  await pres.writeFile({ fileName: OUT });
  await applyTheme(OUT, THEME);
  console.log("ok", OUT);
})();
