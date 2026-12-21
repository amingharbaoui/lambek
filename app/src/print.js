// A chat printed, its messages in order: the print window of the system shows it first, and from there it goes to
// paper or to a PDF file ("Microsoft Print to PDF", "Save as PDF"). Only the chat is printed, not the app around it,
// laid out as a document: Lambek and the name of the chat at the top of each page, the day and "Page 2 of 5" at the
// bottom (in place of the browser's own header and footer), paragraphs, lists and the tables of results
import "./print.css";
import { language, t } from "./i18n.js";
import { HEADERS, readable } from "./components/PlanActions.jsx";
import { formatTime } from "./clock.js";

// The rows of a table printed at most, the rest said in a line
const PRINTED_ROWS = 500;

// The words of an answer of Lambek, as the conversation shows them
export function answerText(message) {
  const { plan, simulation, execution } = message;
  const text = message.error ? (plan?.answer ?? message.answer) : (execution?.answer ?? simulation?.answer ?? plan?.answer ?? message.answer);
  return [text, message.error, message.note].filter(Boolean).join("\n");
}

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

// Text as a document writes it: a paragraph for each line, the lines that start with "- " or "• " in a list with
// bullets, those that start with "1." or "1)" in a numbered list
function blocksOf(text) {
  const blocks = [];
  let list = null;
  for (const raw of String(text).split("\n")) {
    const line = raw.trim();
    const bullet = line.match(/^[-•*]\s+(.*)$/);
    const numbered = line.match(/^\d+[.)]\s+(.*)$/);
    if (bullet || numbered) {
      const tag = bullet ? "ul" : "ol";
      if (!list || list.tagName.toLowerCase() !== tag) {
        list = element(tag, "print-list");
        blocks.push(list);
      }
      list.append(element("li", "", (bullet ?? numbered)[1]));
      continue;
    }
    list = null;
    if (line) blocks.push(element("p", "print-paragraph", line));
  }
  return blocks;
}

// The rows an answer found (files, disks, services…), as a table with the headers and values of the app
function tableOf(message) {
  const rows = (message.execution?.steps ?? []).flatMap((step) => (Array.isArray(step.output) ? step.output : [])).filter((row) => row && typeof row === "object");
  if (rows.length === 0) return [];
  const columns = Object.keys(rows[0]);
  const table = element("table", "print-table");
  const head = element("thead");
  const top = element("tr");
  for (const key of columns) top.append(element("th", typeof rows[0][key] === "number" ? "number" : "", HEADERS[key] ?? key));
  head.append(top);
  const body = element("tbody");
  for (const row of rows.slice(0, PRINTED_ROWS)) {
    const line = element("tr");
    for (const key of columns) line.append(element("td", typeof row[key] === "number" ? "number" : "", readable(key, row[key])));
    body.append(line);
  }
  table.append(head, body);
  const parts = [table];
  if (rows.length > PRINTED_ROWS) parts.push(element("p", "print-note", t("Showing {0} of {1} rows.", PRINTED_ROWS, rows.length)));
  return parts;
}

// The page that is printed: where it comes from (Lambek), a title, the day, then each message under who said it
export function chatPage(name, messages, when = new Date()) {
  const page = element("article", "print-chat");
  const head = element("header", "print-head");
  const said = messages.filter((message) => !message.busy && (message.role === "user" ? message.text : answerText(message) || tableOf(message).length));
  // (the title once, in bold: where it comes from is at the top of each page, the day at its bottom, the hour on
  // each message)
  head.append(element("h1", "print-title", name));
  page.append(head);
  for (const message of said) {
    const user = message.role === "user";
    const turn = element("section", user ? "print-turn print-request" : "print-turn print-answer");
    const who = element("p", "print-who", user ? t("You") : "Lambek");
    const at = message.at ? element("span", "print-time", formatTime(message.at, { timeStyle: "short" })) : null;
    if (at) who.append(at);
    turn.append(who);
    if (user) turn.append(...blocksOf(message.text));
    else {
      const { plan, simulation, execution } = message;
      const text = message.error ? (plan?.answer ?? message.answer) : (execution?.answer ?? simulation?.answer ?? plan?.answer ?? message.answer);
      if (text) turn.append(...blocksOf(text));
      turn.append(...tableOf(message));
      if (message.error) turn.append(element("p", "print-error", message.error));
      if (message.note) turn.append(element("p", "print-note", message.note));
    }
    page.append(turn);
  }
  return page;
}

// A string of CSS, its quotes and line breaks escaped
function cssString(text) {
  return `"${String(text).replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, " ")}"`;
}

// The margins of each page: Lambek at the top, and the name of the chat from the second page on (the first has it as
// its title); the day and the number of the page at the bottom ("Page {0} of {1}" in the reader's language, its
// numbers counted by the printer)
export function marginsOf(name, when) {
  const number = t("Page {0} of {1}")
    .split(/(\{0\}|\{1\})/)
    .map((part) => (part === "{0}" ? "counter(page)" : part === "{1}" ? "counter(pages)" : part ? cssString(part) : ""))
    .filter(Boolean)
    .join(" ");
  // (each box its own rule: a list of boxes is not read; small, grey, in the font of the page, away from the text)
  const look = 'font: 8pt system-ui, -apple-system, "Segoe UI", sans-serif; color: #777777;';
  const style = element("style", "print-margins");
  style.textContent = `@media print { @page {
    @top-left { content: "Lambek"; ${look} vertical-align: bottom; padding-bottom: 4mm; }
    @top-right { content: ${cssString(name)}; ${look} vertical-align: bottom; padding-bottom: 4mm; }
  }
  @page :first {
    @top-right { content: none; }
    @bottom-left { content: ${cssString(formatTime(when, { dateStyle: "long" }))}; ${look} vertical-align: top; padding-top: 4mm; }
    @bottom-right { content: ${number}; ${look} vertical-align: top; padding-top: 4mm; }
  } }`;
  return style;
}

// The print window opened on the chat; the name of the chat is the name the PDF file is given
export function printChat(name, messages) {
  const title = document.title;
  const when = new Date();
  const shown = name || "Lambek";
  const page = chatPage(shown, messages, when);
  const margins = marginsOf(shown, when);
  document.head.append(margins);
  document.body.append(page);
  document.body.classList.add("printing");
  document.title = shown.replace(/[\\/:*?"<>|]+/g, " ").trim() || "Lambek";
  const done = () => {
    page.remove();
    margins.remove();
    document.body.classList.remove("printing");
    document.title = title;
    window.removeEventListener("afterprint", done);
  };
  window.addEventListener("afterprint", done);
  window.print();
}
