// A chat printed, its messages in order: the print window of the system shows it first, and from there it goes to
// paper or to a PDF file ("Microsoft Print to PDF", "Save as PDF"). Only the chat is printed, not the app around it
import "./print.css";
import { t } from "./i18n.js";

// The words of an answer of Lambek, as the conversation shows them
export function answerText(message) {
  const { plan, simulation, execution } = message;
  const text = message.error ? (plan?.answer ?? message.answer) : (execution?.answer ?? simulation?.answer ?? plan?.answer ?? message.answer);
  return [text, message.error, message.note].filter(Boolean).join("\n");
}

function line(tag, className, text) {
  const element = document.createElement(tag);
  element.className = className;
  element.textContent = text;
  return element;
}

// The page that is printed: a title, the day, then each message under who said it
export function chatPage(name, messages, when = new Date()) {
  const page = document.createElement("article");
  page.className = "print-chat";
  page.append(line("h1", "print-title", name), line("p", "print-date", when.toLocaleString()));
  for (const message of messages) {
    if (message.busy) continue;
    const said = message.role === "user" ? message.text : answerText(message);
    if (!said) continue;
    page.append(line("p", "print-who", message.role === "user" ? t("You") : "Lambek"));
    page.append(line("p", message.role === "user" ? "print-request" : "print-answer", said));
  }
  return page;
}

// The print window opened on the chat; the name of the chat is the name the PDF file is given
export function printChat(name, messages) {
  const title = document.title;
  const page = chatPage(name || "Lambek", messages);
  document.body.append(page);
  document.body.classList.add("printing");
  document.title = (name || "Lambek").replace(/[\\/:*?"<>|]+/g, " ").trim() || "Lambek";
  const done = () => {
    page.remove();
    document.body.classList.remove("printing");
    document.title = title;
    window.removeEventListener("afterprint", done);
  };
  window.addEventListener("afterprint", done);
  window.print();
}
