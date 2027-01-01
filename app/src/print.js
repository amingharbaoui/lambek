// A chat printed, its messages in order: the print window of the system shows it first, and from there it goes to
// paper or to a PDF file ("Microsoft Print to PDF", "Save as PDF"). Only the chat is printed, not the app around it, as
// it is read on the screen: what the user says in blue on the right, what Lambek says in grey on the left,
// laid out as a document: Lambek and the name of the chat at the top of each page, the day and "Page 2 of 5" at the
// bottom (in place of the browser's own header and footer), paragraphs, lists and the tables of results
import "./print.css";
import { sayIn } from "./i18n.js";
import { languageOf } from "./talk.js";
import { headerOf, readable } from "./components/PlanActions.jsx";
import { formatTime } from "./clock.js";

// The rows of a table printed at most, the rest said in a line
const PRINTED_ROWS = 500;

// The words of an answer of Lambek, as the conversation shows them
export function answerText(message) {
  const { plan, simulation, execution } = message;
  const text = message.error ? (plan?.answer ?? message.answer) : (execution?.answer ?? simulation?.answer ?? plan?.answer ?? message.answer);
  return [text, message.error, message.note].filter(Boolean).join("\n");
}

// The short word before a colon that opens an answer ("Oui :") is its verdict, in bold, as in the chat
function marked(node, text) {
  const label = text.match(/^([^:.!?\d"«“„]{1,24}?)(\s?:\s.*)$/);
  if (label) node.append(element("b", "", label[1]), label[2]);
  else node.textContent = text;
  return node;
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
      list.append(marked(element("li"), (bullet ?? numbered)[1]));
      continue;
    }
    list = null;
    if (line) blocks.push(marked(element("p", "print-paragraph"), line));
  }
  return blocks;
}

// The rows an answer found (files, disks, services…), as a table with the headers and values of the chat
function tableOf(message, say) {
  const rows = (message.execution?.steps ?? []).flatMap((step) => (Array.isArray(step.output) ? step.output : [])).filter((row) => row && typeof row === "object");
  if (rows.length === 0) return [];
  const columns = Object.keys(rows[0]);
  const table = element("table", "print-table");
  const head = element("thead");
  const top = element("tr");
  for (const key of columns) top.append(element("th", typeof rows[0][key] === "number" ? "number" : "", headerOf(key, say)));
  head.append(top);
  const body = element("tbody");
  for (const row of rows.slice(0, PRINTED_ROWS)) {
    const line = element("tr");
    for (const key of columns) line.append(element("td", typeof row[key] === "number" ? "number" : "", readable(key, row[key], say)));
    body.append(line);
  }
  table.append(head, body);
  const parts = [table];
  if (rows.length > PRINTED_ROWS) parts.push(element("p", "print-note", say("Showing {0} of {1} rows.", PRINTED_ROWS, rows.length)));
  return parts;
}

// The page that is printed: where it comes from (Lambek), a title, then each message on the side of who said it, its hour
// under it
export function chatPage(name, messages, spoken) {
  const page = element("article", "print-chat");
  const head = element("header", "print-head");
  const said = messages.filter((message) => !message.busy && (message.role === "user" ? message.text || message.attachments?.length : answerText(message) || tableOf(message, sayIn(spoken)).length));
  // (the title once, in bold: where it comes from is at the top of each page, the day at its bottom, the hour on
  // each message)
  head.append(element("h1", "print-title", name));
  page.append(head);
  for (const message of said) {
    const say = sayIn(languageOf(message, spoken));
    const user = message.role === "user";
    const turn = element("section", user ? "print-turn print-request" : "print-turn print-answer");
    if (user) {
      // (the words it answers, the files that go with it, then its own words, line by line as they were written)
      if (message.quote?.text) turn.append(element("blockquote", "print-quote", message.quote.text));
      for (const file of message.attachments ?? []) turn.append(element("p", "print-file", file.name));
      if (message.text) turn.append(element("p", "print-bubble", message.text));
    } else {
      if (message.chose) turn.append(element("p", "print-note", say("Lambek chose: {0}", message.chose)));
      const { plan, simulation, execution } = message;
      const text = message.error ? (plan?.answer ?? message.answer) : (execution?.answer ?? simulation?.answer ?? plan?.answer ?? message.answer);
      if (text) {
        const words = element("div", "print-words");
        words.append(...blocksOf(text));
        turn.append(words);
      }
      turn.append(...tableOf(message, say));
      if (message.error) turn.append(element("p", "print-error", message.error));
      if (message.note) turn.append(element("p", "print-note", message.note));
    }
    // (under the message, on its side, as in any messaging app: the reaction it was given, then the hour)
    const foot = element("p", "print-time", message.at ? formatTime(message.at, { timeStyle: "short" }, say.language) : "");
    if (message.reaction) foot.prepend(element("span", "print-reaction", message.reaction));
    if (foot.textContent) turn.append(foot);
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
export function marginsOf(name, when, say) {
  const number = say("Page {0} of {1}")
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
    @bottom-left { content: ${cssString(formatTime(when, { dateStyle: "long" }, say.language))}; ${look} vertical-align: top; padding-top: 4mm; }
    @bottom-right { content: ${number}; ${look} vertical-align: top; padding-top: 4mm; }
  }
  @page :first {
    @top-right { content: none; }
  } }`;
  return style;
}

// The print window opened on the chat; the name of the chat is the name the PDF file is given
export function printChat(name, messages, spoken) {
  const title = document.title;
  const when = new Date();
  const shown = name || "Lambek";
  const page = chatPage(shown, messages, spoken);
  const margins = marginsOf(shown, when, sayIn(spoken));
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
