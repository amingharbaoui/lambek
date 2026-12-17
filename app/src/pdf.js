// A chat written as a PDF file, its messages in order, and saved where the user chooses. Built here, in the app, from
// the words of the chat (no print window): pdfmake (MIT), in DejaVu Sans (free licence of Bitstream Vera), which has
// the accents and the signs of logic and mathematics that Lambek writes (→, ∀, ≈, λ). Loaded only when asked
import { invoke } from "@tauri-apps/api/core";
import regularUrl from "dejavu-fonts-ttf/ttf/DejaVuSans.ttf?url";
import boldUrl from "dejavu-fonts-ttf/ttf/DejaVuSans-Bold.ttf?url";
import { t } from "./i18n.js";

// A font file of the app, as the text pdfmake reads it (base64)
async function fontData(url) {
  const bytes = new Uint8Array(await (await fetch(url)).arrayBuffer());
  let binary = "";
  for (let at = 0; at < bytes.length; at += 0x8000) binary += String.fromCharCode(...bytes.subarray(at, at + 0x8000));
  return btoa(binary);
}

// The words of an answer of Lambek, as the conversation shows them
export function answerText(message) {
  const { plan, simulation, execution } = message;
  const text = message.error ? (plan?.answer ?? message.answer) : (execution?.answer ?? simulation?.answer ?? plan?.answer ?? message.answer);
  return [text, message.error, message.note].filter(Boolean).join("\n");
}

// The document: a title, the day, then each message under who said it
export function chatDocument(name, messages, when = new Date()) {
  const content = [
    { text: name, style: "title" },
    { text: when.toLocaleString(), style: "date" },
  ];
  for (const message of messages) {
    if (message.busy) continue;
    const said = message.role === "user" ? message.text : answerText(message);
    if (!said) continue;
    content.push({ text: message.role === "user" ? t("You") : "Lambek", style: "who" });
    content.push({ text: said, style: message.role === "user" ? "request" : "answer" });
  }
  return {
    info: { title: name, creator: "Lambek" },
    pageSize: "A4",
    pageMargins: [56, 56, 56, 56],
    content,
    defaultStyle: { font: "DejaVu", fontSize: 10, lineHeight: 1.25 },
    styles: {
      title: { fontSize: 16, bold: true, margin: [0, 0, 0, 2] },
      date: { fontSize: 9, color: "#666666", margin: [0, 0, 0, 14] },
      who: { fontSize: 9, bold: true, color: "#555555", margin: [0, 10, 0, 2] },
      request: { color: "#111111" },
      answer: { color: "#222222" },
    },
  };
}

// The PDF made, then saved where the user says (nothing when the user closes the window); the path it was saved to
export async function saveChatPdf(name, messages) {
  const file = `${(name || "Lambek").replace(/[\\/:*?"<>|]+/g, " ").trim() || "Lambek"}.pdf`;
  const { save } = await import("@tauri-apps/plugin-dialog");
  const path = await save({ defaultPath: file, filters: [{ name: "PDF", extensions: ["pdf"] }] });
  if (!path) return null;
  const { default: pdfMake } = await import("pdfmake/build/pdfmake");
  pdfMake.addVirtualFileSystem({ "DejaVuSans.ttf": await fontData(regularUrl), "DejaVuSans-Bold.ttf": await fontData(boldUrl) });
  pdfMake.addFonts({ DejaVu: { normal: "DejaVuSans.ttf", bold: "DejaVuSans-Bold.ttf", italics: "DejaVuSans.ttf", bolditalics: "DejaVuSans-Bold.ttf" } });
  const buffer = await pdfMake.createPdf(chatDocument(name, messages)).getBuffer();
  await invoke("save_pdf", { path, bytes: Array.from(new Uint8Array(buffer)) });
  return path;
}
