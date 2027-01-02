import { Fragment, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { ArrowLeft, ArrowRight, PanelLeft, Upload, X } from "lucide-react";
import { GhostNodes } from "./components/Icons.jsx";
import AppMenu from "./components/AppMenu.jsx";
import WindowControls from "./components/WindowControls.jsx";
import Dialog from "./components/Dialog.jsx";
import { closeWindow, engineStatus, isDesktop, lambek, onFileDrop, onProgress, pickFiles, stopEngine, toAttachment, toggleFullscreen, withAttachments } from "./lambek.js";
import useTheme from "./useTheme.js";
import { keys as keyLabel, platform } from "./platform.js";
import useChats from "./useChats.js";
import { load, save } from "./storage.js";
import { pointOf } from "./zoom.js";
import { CLOCK_CHANGED } from "./clock.js";
import { PROFILE } from "./profile.js";
import Sidebar, { chatOrder, PointMenu } from "./components/Sidebar.jsx";
import Toast from "./components/Toast.jsx";
import ChatHeading from "./components/ChatHeading.jsx";
import Home from "./components/Home.jsx";
import Composer from "./components/Composer.jsx";
import Connectors, { preloadConnectors } from "./components/Tools.jsx";
import About from "./components/About.jsx";
import Welcome, { openWelcome, welcomes } from "./components/Welcome.jsx";
import Settings from "./components/Settings.jsx";
import Decision, { Decision as Choice } from "./components/Decision.jsx";
import { Answer, Request, WaitingRequest } from "./components/Message.jsx";
import { preloadSettings } from "./useEngine.js";
import { preloadEmoji } from "./components/EmojiPicker.jsx";
import Selection from "./components/Selection.jsx";
import { language as uiLanguage, sayIn, t } from "./i18n.js";
import { languageOf, Talk } from "./talk.js";


const SHORTCUTS = [
  ["Enter", t("Send")],
  ["Shift+Enter", t("New line")],
  ["Up / Down", t("Choose an answer to a question")],
  ["Ctrl+Enter", t("Send waiting messages now")],
  ["Esc", t("Stop, or back to the chat")],
  ["Ctrl+N", t("New chat")],
  ["Ctrl+Shift+N", t("Incognito")],
  ["Ctrl+O", t("Add files")],
  ["Ctrl+B", t("Sidebar")],
  ["Ctrl+K", t("Search chats")],
  ["Ctrl+,", t("Settings")],
  ["Ctrl+/", t("Keyboard shortcuts")],
  ["Ctrl+Tab", t("Next chat")],
  [platform === "mac" ? "Ctrl+[ / Ctrl+]" : "Alt+Left / Alt+Right", t("Back, forward")],
  ["Ctrl+= / Ctrl+-", t("Zoom in, zoom out")],
  [platform === "mac" ? "Control+Ctrl+F" : "F11", t("Full screen")],
];

const ZOOMS = [0.8, 0.9, 1, 1.1, 1.25, 1.5];
// The sizes of the text of the chat, in px (15 by default); the rest of the window keeps its size
const TEXT_SIZES = [12, 13, 14, 15, 16, 17, 18, 20, 22, 24];
const TEXT_SIZE = 15;
const BACK_KEYS = keyLabel(platform === "mac" ? "Ctrl+[" : "Alt+Left");
const FORWARD_KEYS = keyLabel(platform === "mac" ? "Ctrl+]" : "Alt+Right");


// Results keep at most this many rows; a chat above these sizes is compacted
const KEPT_ROWS = 500;
const LONG_CHAT_BYTES = 1500000;
const LONG_CHAT_MESSAGES = 80;
const RECENT_MESSAGES = 20;

function keepRows(execution) {
  return {
    ...execution,
    steps: execution.steps.map((step) =>
      Array.isArray(step.output) && step.output.length > KEPT_ROWS ? { ...step, output: step.output.slice(0, KEPT_ROWS), total: step.total ?? step.output.length } : step,
    ),
  };
}

// An old answer keeps its text, but not its rows, files, and details
function shrink(message) {
  const patch = { compacted: true, events: [] };
  if (message.execution) {
    patch.execution = {
      ...message.execution,
      steps: message.execution.steps.map((step) =>
        Array.isArray(step.output) ? { ...step, output: step.output.slice(0, 20), total: step.total ?? step.output.length } : step,
      ),
    };
  }
  if (message.simulation) patch.simulation = { ...message.simulation, steps: message.simulation.steps.map((step) => ({ ...step, affected: step.affected.slice(0, 20) })) };
  if (message.plan?.trace) patch.plan = { ...message.plan, trace: [] };
  return patch;
}

// Undo, copy, paste... on the text field that has the focus
function editCommand(command) {
  if (command === "paste") {
    navigator.clipboard
      ?.readText()
      .then((text) => document.execCommand("insertText", false, text))
      .catch(() => {});
    return;
  }
  document.execCommand(command);
}

// The name of a chat, from what its first plan does; the whole text, the screen cuts it where it must
function summarize(plan) {
  const sentences = plan.sentences ?? [];
  if (sentences.length === 0) return plan.steps?.find((step) => step.title)?.title ?? t("New chat");
  const text = sentences[0].replace(/\s+/g, " ").trim();
  const first = text.charAt(0).toUpperCase() + text.slice(1);
  const more = sentences.length - 1;
  return more > 0 ? sayIn(plan.language)(more === 1 ? "{0} and {1} more step" : "{0} and {1} more steps", first, more) : first;
}

// The requests that led to a plan, the last one being its own. After a restart, Lambek reads them again to find it back
function madeBy(messages, id) {
  const at = messages.findIndex((message) => message.plan?.id === id);
  return messages
    .slice(0, at + 1)
    .filter((message) => message.plan && message.request && message.kind !== "run")
    .map((message) => message.request)
    .slice(-6);
}

// An answer whose plan gave the chat its name
function namesChat(message) {
  return message.plan?.status === "Ready" && message.plan.steps?.some((step) => step.action);
}

// What Lambek says it does, for each stage the engine reports. Writing comes last: once the steps are in order, what is
// left is the answer
const doing = (word, language, ...values) => ({ word: sayIn(language)(word, ...values), language });
const STAGES = {
  Split: "Reading your request",
  Read: "Reading your request",
  Match: "Finding what to do",
  Check: "Checking the plan",
  Order: "Writing the answer",
};

// While a plan is previewed or run: where it reads, or that it prepares or makes its changes. The request itself is just
// above, so it is not said again
function doingStep(plan, step, language, preview = false) {
  const count = plan.steps?.length ?? 1;
  if (count > 1 && step) return doing("Step {0} of {1}", language, step, count);
  if (!plan.steps?.every((one) => one.reads)) return doing(preview ? "Preparing a preview" : "Making the changes", language);
  const where = plan.targets?.length > 0 ? null : plan.steps[0]?.parameters?.Path;
  return where ? doing("Reading {0}", language, where) : doing("Reading", language);
}

function simulationDetail(simulation) {
  const count = simulation.steps.reduce((sum, step) => sum + step.count, 0);
  return `${simulation.status.toLowerCase()}, ${count} item(s)${simulation.confirmationCode ? `, code ${simulation.confirmationCode}` : ""}`;
}

// Whether a simulated plan waits for a yes: changes do, unless all they do is add what is not there yet
const asks = (simulation) => simulation.asks ?? simulation.risk !== "low";

// The end of the conversation, reached at once in a chat just opened; else the whole conversation slides up with a small
// spring as the new message comes in under it
const SPRING = "linear(0, 0.42 14%, 0.86 28%, 1.03 42%, 1.05 52%, 1.01 72%, 1)";
function toEnd(box, slides) {
  if (!box) return;
  const before = box.scrollTop;
  box.scrollTop = box.scrollHeight;
  const moved = box.scrollTop - before;
  if (!slides || moved < 1 || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  box.querySelector(".turns")?.animate([{ transform: `translateY(${moved}px)` }, { transform: "none" }], { duration: 520, easing: SPRING });
}

// The app opens without what the engine has still not answered after this long
const LONGEST = 10000;

export default function App() {
  const [incognito, setIncognito] = useState(false);
  const theme = useTheme(incognito);
  const chats = useChats(incognito);
  const [sidebarOpen, setSidebarOpen] = useState(() => load("lambek.sidebar", true));
  const [engine, setEngine] = useState(null);
  const [categories, setCategories] = useState([]);
  const [draft, setDraft] = useState("");
  const [focusToken, setFocusToken] = useState(0);
  const [textMenu, setTextMenu] = useState(null);
  // (the times are written again when the settings change how: 24 or 12 hours, the time zone)
  const [, setClockTick] = useState(0);
  useEffect(() => {
    const tick = () => setClockTick((value) => value + 1);
    window.addEventListener(CLOCK_CHANGED, tick);
    return () => window.removeEventListener(CLOCK_CHANGED, tick);
  }, []);


  // Like a native app, the right click opens the app's own menu, never the web one (no Print, no Inspect): copy what is
  // selected, cut and paste where one writes, select all, and reply to the words selected in the conversation
  useEffect(() => {
    const open = (event) => {
      // (a menu of the app's own already opened, as on a chat of the sidebar)
      if (event.defaultPrevented) return;
      event.preventDefault();
      const field = event.target.closest?.("input, textarea, [contenteditable='true']");
      const selected = String(window.getSelection?.() ?? "").replace(/\s+/g, " ").trim();
      const turns = document.querySelector(".turns");
      const range = window.getSelection?.().rangeCount ? window.getSelection().getRangeAt(0) : null;
      const inChat = Boolean(selected && turns && range && (turns.contains(range.commonAncestorContainer) || range.intersectsNode(turns)));
      const items = [];
      if (field) {
        const start = field.selectionStart ?? 0;
        const some = field.selectionEnd != null ? field.selectionEnd > start : Boolean(selected);
        if (some) items.push({ label: t("Cut"), onSelect: () => editCommand("cut") });
        if (some) items.push({ label: t("Copy"), onSelect: () => editCommand("copy") });
        items.push({ label: t("Paste"), onSelect: () => editCommand("paste") });
        items.push({ label: t("Select all"), onSelect: () => editCommand("selectAll") });
      } else if (selected) {
        items.push({ label: t("Copy"), onSelect: () => editCommand("copy") });
        if (turns) {
          items.push({
            label: t("Select all"),
            onSelect: () => {
              const all = document.createRange();
              all.selectNodeContents(turns);
              window.getSelection()?.removeAllRanges();
              window.getSelection()?.addRange(all);
            },
          });
        }
        if (inChat) {
          items.push({ separator: "reply" });
          // (the box of Selection.jsx, opened on the words selected)
          items.push({ label: t("Reply"), onSelect: () => window.dispatchEvent(new Event("lambek:reply")) });
        }
      }
      if (items.length > 0) setTextMenu({ at: pointOf(event), items });
    };
    document.addEventListener("contextmenu", open);
    return () => document.removeEventListener("contextmenu", open);
  }, []);
  const [attachments, setAttachments] = useState([]);
  const [dragging, setDragging] = useState(false);
  // Messages sent while Lambek works: each waits its turn, in its own chat, and goes as soon as Lambek is free
  const [queue, setQueue] = useState([]);
  const [peek, setPeek] = useState(false);
  // The app opens once all that its pages show is there, so none of them is ever seen half empty
  const [opening, setOpening] = useState(isDesktop);
  // The welcome of the first time, before all the rest: the engine gets ready behind it
  const [welcome, setWelcome] = useState(welcomes);
  const [dialog, setDialog] = useState(null);
  const [zoom, setZoom] = useState(() => load("lambek.zoom", 1));
  const [textSize, setTextSize] = useState(() => (TEXT_SIZES.includes(load("lambek.chatText", TEXT_SIZE)) ? load("lambek.chatText", TEXT_SIZE) : TEXT_SIZE));
  const history = useRef({ stack: [{ chatId: null }], index: 0 });
  const [canGo, setCanGo] = useState({ back: false, forward: false });
  const conversation = useRef(null);
  const atBottom = useRef(true);
  const lastTop = useRef(0);
  const search = useRef(null);
  const peekTimer = useRef(null);
  const running = useRef(null);
  const stopped = useRef(new Set());
  const latestSetProgress = useRef(null);
  const latestSetServer = useRef(null);

  const messages = chats.current?.messages ?? [];
  const busyMessage = messages.find((message) => message.busy);
  const busy = Boolean(busyMessage);
  const lastPlanMessage = useMemo(() => [...messages].reverse().find((message) => message.plan?.steps.some((step) => step.action)), [messages]);

  // Engine, then what it can do
  const loadCategories = useCallback(() => {
    return lambek("categories", { language: uiLanguage })
      .then(setCategories)
      .catch(() => setCategories([]));
  }, []);

  useEffect(() => {
    engineStatus()
      .then((ready) => {
        setEngine({ ok: true, version: ready.version, error: ready.mcpError });
        const all = Promise.all([loadCategories(), preloadSettings(), preloadConnectors()]);
        return Promise.race([all, new Promise((resolve) => setTimeout(resolve, LONGEST))]);
      })
      .catch((error) => setEngine({ ok: false, error: String(error) }))
      .finally(() => {
        setOpening(false);
        preloadEmoji();
      });
  }, [loadCategories]);

  // Live stages from the engine
  useEffect(() => {
    let stopListening = () => {};
    onProgress((event) => {
      const current = running.current;
      // (a server says where it is: its row is written, the words of the status stay)
      if (current && event.server) {
        latestSetServer.current(current.chatId, current.messageId, event.server, event.state, event.count ?? -1);
        return;
      }
      if (!current) return;
      const now = current.plan && (event.stage === "Simulate" || event.stage === "Run") ? doingStep(current.plan, event.step, current.language, event.stage === "Simulate") : STAGES[event.stage] && doing(STAGES[event.stage], current.language);
      if (now) latestSetProgress.current(current.chatId, current.messageId, now, event.percent, event.types ? { [event.step]: event.types } : null, event.stage, event.step);
    }).then((unlisten) => (stopListening = unlisten));
    return () => stopListening();
  }, []);

  // Files dropped on the window
  useEffect(() => {
    let stop = () => {};
    onFileDrop((payload) => {
      if (payload.type === "enter" || payload.type === "over") setDragging(true);
      if (payload.type === "leave") setDragging(false);
      if (payload.type === "drop") {
        setDragging(false);
        addAttachments(payload.paths.map((path) => toAttachment(path)));
      }
    }).then((unlisten) => (stop = unlisten));
    return () => stop();
  }, []);

  useEffect(() => {
    save("lambek.sidebar", sidebarOpen);
  }, [sidebarOpen]);

  useEffect(() => {
    document.documentElement.style.zoom = String(zoom);
    save("lambek.zoom", zoom);
  }, [zoom]);

  // The text of the chat alone takes its size
  useEffect(() => {
    const root = document.documentElement.style;
    root.setProperty("--chat", `${textSize}px`);
    save("lambek.chatText", textSize);
  }, [textSize]);

  // The newest message and its status stay in view, unless the user reads higher up
  const lastBusy = Boolean(messages.at(-1)?.busy);
  const busyStage = `${busyMessage?.busy.word ?? ""}${Object.keys(busyMessage?.busy.types ?? {}).length}`;
  const shownChat = useRef(null);
  useEffect(() => {
    const opened = shownChat.current !== chats.currentId;
    shownChat.current = chats.currentId;
    if (opened) {
      atBottom.current = true;
    }
    if (atBottom.current) toEnd(conversation.current, !opened);
  }, [messages.length, queue.length, lastBusy, busyStage, chats.currentId]);

  // The box one writes in grows (a question opens in it, a long message): the conversation keeps its last line in view
  const inChat = messages.length > 0;
  useEffect(() => {
    const box = conversation.current;
    if (!inChat || !box) return;
    const watch = new ResizeObserver(() => atBottom.current && (box.scrollTop = box.scrollHeight));
    watch.observe(box);
    return () => watch.disconnect();
  }, [inChat]);

  // Scrolling up leaves the bottom; coming back near it follows again
  function followScroll() {
    const box = conversation.current;
    if (!box) return;
    const near = box.scrollHeight - box.scrollTop - box.clientHeight < 80;
    if (near) atBottom.current = true;
    else if (box.scrollTop < lastTop.current - 2) atBottom.current = false;
    lastTop.current = box.scrollTop;
  }

  // Back and forward: every chat the user opens is a step
  useEffect(() => {
    const record = history.current;
    const here = record.stack[record.index];
    // Nothing new, or a step back or forward that already moved the index
    if (here.chatId === chats.currentId) return;
    record.stack = [...record.stack.slice(0, record.index + 1), { chatId: chats.currentId }].slice(-50);
    record.index = record.stack.length - 1;
    setCanGo({ back: record.index > 0, forward: false });
  }, [chats.currentId]);

  // Incognito has its own chats, so it starts its own history
  useEffect(() => {
    history.current = { stack: [{ chatId: null }], index: 0 };
    setCanGo({ back: false, forward: false });
  }, [incognito]);

  function go(step) {
    const record = history.current;
    const exists = (place) => !place.chatId || chats.chats.some((chat) => chat.id === place.chatId);
    let target = record.index + step;
    while (target >= 0 && target < record.stack.length && !exists(record.stack[target])) target += step;
    if (target < 0 || target >= record.stack.length) return;

    const place = record.stack[target];
    record.index = target;
    chats.open(place.chatId);
    setCanGo({ back: target > 0, forward: target < record.stack.length - 1 });
  }

  // A message that cannot wait goes first, and what Lambek was reading waits its turn again: it keeps its place in the
  // conversation, in the lighter ink of what waits, and is asked just after the urgent one, as it was, with what was said
  // before it. Only a change already approved is not asked again by itself: it stays stopped, as with Stop
  function sendNow(text, files) {
    const typed = text.trim();
    if (!typed && files.length === 0) return;
    const current = running.current;
    if (!busy || !current) {
      ask(text, files);
      return;
    }
    const index = messages.findIndex((message) => message.id === current.messageId);
    const answer = messages[index];
    const request = answer?.answers ? messages.find((message) => message.id === answer.answers.id) : messages[index - 1];
    const approved = current.kind === "run" && answer?.simulation?.risk !== "low";
    const later = [];
    if (request?.role === "user" && !answer.chose && !approved) {
      const reply = request.quote ? { text: request.quote.text, said: request.quote.said, message: request.quote.to } : null;
      later.push({ id: `${Date.now()}-later`, chatId: current.chatId, text: request.text, files: request.attachments ?? [], alone: true, again: request.id, reply });
    }
    setQueue((others) => [{ id: `${Date.now()}-now`, chatId: chats.currentId, text: typed, files, alone: true }, ...later, ...others]);
    stop();
    if (later.length > 0) {
      chats.removeMessage(current.chatId, answer.id);
      chats.updateMessage(current.chatId, request.id, { waiting: true });
    }
  }

  // A waiting message taken back into the composer, to change it before it goes
  function editWaiting(item) {
    setQueue((current) => current.filter((other) => other.id !== item.id));
    setDraft((draft) => (draft.trim() ? `${draft}\n${item.text}` : item.text));
    if (item.files.length > 0) setAttachments((current) => [...current, ...item.files]);
    setFocusToken((token) => token + 1);
  }

  // What waits in this chat goes as soon as Lambek is free: what was written meanwhile all at once, one line each, so one
  // answer takes it all (with its own files; the draft is kept); an urgent message, or one that waits its turn again,
  // alone. That last one also waits for the answer to a plan that needs a yes
  const waitingHere = queue.filter((item) => item.chatId === chats.currentId);
  useEffect(() => {
    if (busy || waitingHere.length === 0) return;
    const [first] = waitingHere;
    if (first.again && waiting) return;
    const next = first.alone ? [first] : waitingHere.filter((item) => !item.alone);
    const ids = new Set(next.map((item) => item.id));
    setQueue((current) => current.filter((item) => !ids.has(item.id)));
    // (one whose request was taken away meanwhile, by an edit above it, is no longer asked)
    const place = first.again ? messages.findIndex((message) => message.id === first.again) : -1;
    if (first.again && place < 0) return;
    ask(next.map((item) => item.text).join("\n"), next.flatMap((item) => item.files), first.again ? messages.slice(0, place) : null, first.reply ?? null, first.again ?? null);
  });
  // (those shown under the conversation: one that waits again is in it, at its place)
  const waitingUnder = waitingHere.filter((item) => !item.again);

  // Typing in the chat, outside the bubble, writes in the bubble: a letter or a paste moves the focus there first, and
  // the browser puts the text where the focus now is. Never a shortcut, never in a field, a dialog or another page
  useEffect(() => {
    function onType(event) {
      if (dialog || event.defaultPrevented || event.altKey || event.isComposing) return;
      const paste = (event.ctrlKey || event.metaKey) && event.key.toLowerCase() === "v";
      if (!paste && (event.ctrlKey || event.metaKey || event.key.length !== 1)) return;
      const here = document.activeElement;
      if (here && (here.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(here.tagName))) return;
      if (here?.closest?.("[role=menu], [role=dialog]")) return;
      const field = document.querySelector(".composer textarea");
      if (!field) return;
      field.focus();
      field.setSelectionRange(field.value.length, field.value.length);
    }
    document.addEventListener("keydown", onType);
    return () => document.removeEventListener("keydown", onType);
  }, [dialog]);

  // Keyboard shortcuts
  useEffect(() => {
    function onKey(event) {
      const mod = event.ctrlKey || event.metaKey;
      const key = event.key.toLowerCase();
      const back = platform === "mac" ? event.metaKey && key === "[" : event.altKey && key === "arrowleft";
      const forward = platform === "mac" ? event.metaKey && key === "]" : event.altKey && key === "arrowright";
      if (back || forward) {
        event.preventDefault();
        go(back ? -1 : 1);
      } else if (mod && key === "a" && !dialog && !document.activeElement?.closest?.("input, textarea, [contenteditable]")) {
        // (all of the conversation, not the window around it)
        const turns = document.querySelector(".turns");
        if (!turns) return;
        event.preventDefault();
        window.getSelection()?.selectAllChildren(turns);
      } else if (mod && event.shiftKey && key === "n") {
        event.preventDefault();
        toggleIncognito();
      } else if (mod && key === "n") {
        event.preventDefault();
        newChat();
      } else if (mod && key === "b") {
        event.preventDefault();
        setSidebarOpen((open) => !open);
      } else if (mod && key === "/") {
        event.preventDefault();
        setDialog("keys");
      } else if (mod && key === ",") {
        event.preventDefault();
        setDialog("settings");
      } else if (mod && key === "k") {
        event.preventDefault();
        setSidebarOpen(true);
        setTimeout(() => search.current?.focus(), 0);
      } else if (mod && key === "o") {
        event.preventDefault();
        addFiles();
      } else if (mod && key === "tab") {
        event.preventDefault();
        goChat(event.shiftKey ? -1 : 1);
      } else if (mod && (key === "=" || key === "+")) {
        event.preventDefault();
        zoomBy(1);
      } else if (mod && key === "-") {
        event.preventDefault();
        zoomBy(-1);
      } else if (mod && key === "0") {
        event.preventDefault();
        setZoom(1);
      } else if (key === "f11" || (platform === "mac" && event.metaKey && event.ctrlKey && key === "f")) {
        event.preventDefault();
        toggleFullscreen().catch(() => {});
      } else if (mod && key === "q" && platform !== "windows") {
        event.preventDefault();
        closeWindow();
      } else if (key === "escape" && running.current && !dialog) {
        // (over a window, Esc closes the window)
        stop();
      }
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  });

  function zoomBy(direction) {
    setZoom((current) => {
      const index = ZOOMS.indexOf(current);
      return ZOOMS[Math.min(ZOOMS.length - 1, Math.max(0, (index < 0 ? 2 : index) + direction))];
    });
  }

  async function addFiles() {
    addAttachments(await pickFiles());
    setFocusToken((token) => token + 1);
  }

  // Previous and next chat, in the order of the sidebar
  function goChat(direction) {
    const order = chatOrder(chats.chats);
    if (order.length === 0) return;
    const index = order.findIndex((chat) => chat.id === chats.currentId);
    const next = order[(index + direction + order.length) % order.length];
    chats.open(next.id);
  }

  function addAttachments(files) {
    setAttachments((current) => [...current, ...files.filter((file) => !current.some((item) => item.path === file.path))]);
  }

  function openConnectors() {
    setDialog("connectors");
  }

  function newChat() {
    chats.open(null);
    setFocusToken((token) => token + 1);
  }

  function toggleIncognito() {
    setIncognito((value) => !value);
  }

  // Sidebar: hovering its button or the left edge shows it above the chat, a click pins it
  function peekSidebar(open) {
    if (sidebarOpen) return;
    clearTimeout(peekTimer.current);
    peekTimer.current = setTimeout(() => setPeek(open), open ? 90 : 280);
  }

  // Stop: the answer is dropped; a run also stops the engine, which starts again on the next request
  function stop() {
    const current = running.current;
    if (!current) return;
    stopped.current.add(current.messageId);
    running.current = null;
    const note = sayIn(current.language)(current.kind === "run" ? "Stopped. Finished steps are in the audit log." : "Stopped.");
    chats.updateMessage(current.chatId, current.messageId, (message) => ({ busy: null, note, reading: message.busy?.types ?? message.reading }));
    if (current.kind === "run") stopEngine().catch(() => {});
  }

  // The status under a message follows what the engine is doing
  // (the stage and the step too, so the plan drawn in the answer shows the step being simulated or run)
  function setProgress(chatId, messageId, now, percent, types = null, stage = null, step = null) {
    chats.updateMessage(chatId, messageId, (message) =>
      message.busy ? { busy: { ...message.busy, ...now, percent, stage, step, types: types ? { ...message.busy.types, ...types } : message.busy.types } } : {},
    );
  }
  latestSetProgress.current = setProgress;

  // Where a server of the plan is, while Lambek works on it: its row in the answer is written from this
  function setServer(chatId, messageId, server, state, count) {
    chats.updateMessage(chatId, messageId, (message) =>
      message.busy ? { busy: { ...message.busy, servers: { ...message.busy.servers, [server]: { state, count } } } } : {},
    );
  }
  latestSetServer.current = setServer;

  // One engine call, shown as a working status on the message, then logged
  async function work(chatId, messageId, now, call, onResult, kind = "read", plan = null) {
    const startedAt = performance.now();
    running.current = { chatId, messageId, kind, language: now.language, plan };
    // (reading, previewing and running one request count as one wait; the time the user takes to say yes does not)
    chats.updateMessage(chatId, messageId, (message) => ({
      busy: { ...now, percent: null, since: message.worked && Date.now() - message.worked.until < 1000 ? message.worked.since : Date.now() },
      error: null,
      note: null,
    }));
    try {
      const result = await call();
      if (stopped.current.delete(messageId)) return null;
      running.current = null;
      const ms = performance.now() - startedAt;
      chats.updateMessage(chatId, messageId, (message) => {
        const patch = onResult(result, message, ms);
        return { busy: null, worked: { since: message.busy?.since ?? Date.now(), until: Date.now() }, ...patch, events: [...(message.events ?? []), ...(patch.events ?? [])] };
      });
      return result;
    } catch (error) {
      if (stopped.current.delete(messageId)) return null;
      running.current = null;
      chats.updateMessage(chatId, messageId, (message) => ({ busy: null, error: String(error), reading: message.busy?.types ?? message.reading }));
      return null;
    }
  }

  // A ready plan goes on by itself: reading and adding run, other changes wait for a yes or a code in the chat
  async function proceed(chatId, messageId, plan) {
    // (a plan written as a program: the program is the answer, and nothing runs)
    if (plan.status !== "Ready" || plan.program || plan.steps.every((step) => step.output === "code")) return;
    const spoken = languageOf({ plan }, chats.current?.language);
    const onlyTools = plan.steps.every((step) => step.output === "mcp");
    const simulation = await work(chatId, messageId, onlyTools ? doing("Preparing the call", spoken) : doingStep(plan, 0, spoken, true), () => lambek("simulate", { id: plan.id, language: spoken }), (simulation, message, ms) => ({
      simulation,
      execution: null,
      events: [{ stage: "Simulate", label: simulation.status === "NeedsAccess" ? t("Waiting for access") : t("Simulated"), detail: simulationDetail(simulation), ms }],
    }), "read", plan);
    if (simulation?.status === "Ready" && !asks(simulation)) run(chatId, messageId, plan, simulation);
  }

  function run(chatId, messageId, plan, simulation, typedCode) {
    const servers = [...new Set(plan.steps.filter((step) => step.output === "mcp").map((step) => step.action.split(".")[0].replace(/^mcp-/, "")))];
    const spoken = languageOf({ plan }, chats.current?.language);
    const act = servers.length > 0 && plan.steps.every((step) => step.output === "mcp") ? doing("Calling {0}", spoken, servers.join(", ")) : doingStep(plan, 0, spoken);
    const needsApproval = simulation.risk !== "low";
    return work(
      chatId,
      messageId,
      act,
      async () => {
        if (needsApproval) {
          await lambek("approve", { id: plan.id, confirmation: typedCode ?? "" });
        }
        return lambek("run", { id: plan.id });
      },
      (execution, _message, ms) => ({
        plan,
        simulation,
        execution: keepRows(execution),
        events: [
          ...(needsApproval ? [{ stage: "Approve", detail: "approval bound to the plan hash and the files" }] : []),
          { stage: "Run", label: execution.status === "Completed" ? t("Ran") : t("Stopped"), detail: execution.reason ?? execution.status.toLowerCase(), ms },
        ],
      }),
      "run",
      plan,
    );
  }

  // A long chat is compacted, with the only progress bar of the app
  const compacting = useRef(false);
  useEffect(() => {
    const chat = chats.current;
    if (!chat || busy || compacting.current) return;
    const older = chat.messages.slice(0, -RECENT_MESSAGES).filter((message) => message.role === "lambek" && !message.compacted && !message.busy);
    if (older.length === 0) return;
    const long = JSON.stringify(chat).length > LONG_CHAT_BYTES || chat.messages.length - (chat.compactedUpTo ?? 0) > LONG_CHAT_MESSAGES;
    if (long) compact(chat.id, chat.messages.length, older.map((message) => message.id));
  }, [messages]);

  async function compact(chatId, count, ids) {
    compacting.current = true;
    const spoken = chats.current?.language;
    const now = doing("Summarizing the chat", spoken);
    const { messageId } = chats.addMessage({ role: "lambek", request: "" }, chatId);
    chats.updateMessage(chatId, messageId, { busy: { ...now, percent: 0, progress: true } });
    for (let index = 0; index < ids.length; index += 4) {
      for (const id of ids.slice(index, index + 4)) chats.updateMessage(chatId, id, shrink);
      chats.updateMessage(chatId, messageId, { busy: { ...now, percent: (Math.min(ids.length, index + 4) / ids.length) * 100, progress: true } });
      await new Promise((resolve) => setTimeout(resolve, 45));
    }
    chats.updateMessage(chatId, messageId, { busy: null, note: sayIn(spoken)("Old results in this chat were shortened to save space.") });
    chats.updateChat(chatId, { compactedUpTo: count });
    compacting.current = false;
  }

  // The last plan that waits for a yes or a code
  const waiting = useMemo(() => {
    const message = [...messages].reverse().find((item) => item.role === "lambek" && !item.busy && (item.plan || item.answer));
    if (!message?.simulation || message.execution || message.cancelled || message.simulation.status !== "Ready" || !asks(message.simulation)) return null;
    // Nothing would change: there is nothing to confirm
    const changes = message.simulation.steps.some((step) => step.count > 0) || message.plan.steps.some((step) => step.output === "mcp");
    if (!changes) return null;
    return message;
  }, [messages]);

  // The last answer that asks a question with known answers ("Which log?"): Lambek offers them over the chat box
  const choosing = useMemo(() => {
    const message = messages.at(-1);
    if (message?.role !== "lambek" || message.busy || message.dismissed || message.plan?.status !== "NeedsInput") return null;
    const step = message.plan.steps.find((item) => item.offers?.length > 0);
    return step ? { message, step } : null;
  }, [messages]);

  // A question a yes or a no answers ("did you mean ...?") is asked over the chat box too. Any other one ("In which
  // folder?") stays in the answer: it is answered in the chat box, and a second line to write on would only repeat it
  const asking = useMemo(() => {
    const message = messages.at(-1);
    if (message?.role !== "lambek" || message.busy || message.dismissed || message.plan?.status !== "NeedsInput") return null;
    if (!message.plan.suggestion) return null;
    const step = message.plan.steps?.find((item) => item.questions?.length > 0 && !(item.offers?.length > 0));
    const acts = message.plan.steps?.some((item) => item.action);
    // (a request not understood, said otherwise: the question is the proposal itself)
    if (!acts) return { message, question: sayIn(languageOf(message, chats.current?.language))("Did you mean “{0}”?", message.plan.suggestion) };
    return step ? { message, question: step.questions[0] } : null;
  }, [messages]);

  // The last answer that needs a folder Lambek has no access to yet: it asks over the chat box, as its other questions
  const granting = useMemo(() => {
    const message = messages.at(-1);
    if (message?.role !== "lambek" || message.busy || message.dismissed) return null;
    const needs = message.execution?.status === "NeedsAccess" ? message.execution : !message.execution && message.simulation?.status === "NeedsAccess" ? message.simulation : null;
    return needs?.access?.length > 0 ? { message, folders: needs.access } : null;
  }, [messages]);

  // Access given for good: kept by the engine, then the same plan checked again, as if asked once more
  async function grant({ message, folders }) {
    chats.updateMessage(chats.currentId, message.id, { dismissed: true });
    const said = sayIn(languageOf(message, chats.current?.language))(folders.length === 1 ? "Always for this folder" : "Always for these folders");
    const { chatId } = chats.addMessage({ role: "user", text: said });
    const { messageId } = chats.addMessage({ role: "lambek", request: said, kind: "edit", plan: message.plan, title: message.title }, chatId);
    try {
      for (const path of folders) await lambek("access", { path });
    } catch (error) {
      chats.updateMessage(chatId, messageId, { error: String(error) });
      return;
    }
    proceed(chatId, messageId, message.plan);
  }

  // A choice picked: the value set in the plan as it is, or the start of the sentence it stands for put in the chat
  // box, to be finished ("list the .log files in " and the folder); the chat keeps what was picked, as if written
  // Skipped, the choice is Lambek's alone: the chat keeps "Skip" as what was said, and the answer says what Lambek chose
  async function pick({ message, step }, offer, skipped = false) {
    const spoken = languageOf(message, chats.current?.language);
    const say = sayIn(spoken);
    chats.updateMessage(chats.currentId, message.id, { dismissed: true });
    // (a choice that sends a request: the request written right, sent as if typed, so the person sees what is sent)
    if (offer.say && offer.send) return ask(offer.say);
    // (a choice to do nothing: nothing is sent, Lambek only says so, in the words the engine gave)
    if (offer.stop) {
      const said = skipped ? say("Skip") : offer.label;
      const { chatId } = chats.addMessage({ role: "user", text: said });
      chats.addMessage({ role: "lambek", request: said, chose: skipped ? offer.label : null, kind: "explain", answer: offer.reply }, chatId);
      return;
    }
    if (offer.say) {
      setDraft(offer.say);
      setFocusToken((token) => token + 1);
      return;
    }
    const said = skipped ? say("Skip") : offer.label;
    const { chatId } = chats.addMessage({ role: "user", text: said });
    const { messageId } = chats.addMessage({ role: "lambek", request: said, chose: skipped ? offer.label : null }, chatId);
    const result = await work(chatId, messageId, doing("Reading your request", spoken), () => lambek("edit", { id: message.plan.id, step: step.step, name: offer.name, value: offer.value, server: offer.server ?? null }), (result, _message, ms) => ({
      kind: "edit",
      plan: result,
      title: message.title,
      elapsed: ms,
    }));
    if (result?.status === "Ready") proceed(chatId, messageId, result);
  }

  // From the composer, or an edited request that takes the place of the old one:
  // then only the messages before it count
  // A reply to words of the conversation (reply: the words, who said them, the message they are in) is shown with the
  // words quoted in it. Lambek reads the words of the reply alone (quoted words glued to them were read as a name or
  // a path), on the plan of the message answered: its own, or that of the answer to the request answered ("than 300
  // MB" under "than 100 MB" changes that plan)
  // A request asked again after an urgent one (again: its message) also counts only the messages it came after. It is not
  // written twice: the answer comes under the last message, with the words it answers, and the chat keeps its name
  async function ask(text, sentFiles = null, before = null, reply = null, again = null) {
    const files = sentFiles ?? attachments;
    const typed = text.trim();
    const hasPlan = (message) => message?.plan?.steps?.some((item) => item.action);
    const index = reply?.message ? messages.findIndex((message) => message.id === reply.message) : -1;
    const answered = index >= 0 ? messages[index] : null;
    const answerTo = messages.find((message) => message.answers?.id === answered?.id) ?? messages[index + 1];
    const answeredPlan = hasPlan(answered) ? answered : answered?.role === "user" && hasPlan(answerTo) ? answerTo : null;
    const quoted = reply?.text ? (reply.text.length > 300 ? `${reply.text.slice(0, 300)}…` : reply.text) : "";
    const request = withAttachments(typed, files);
    // (right after "did you mean ...?", the answer is to that question: a yes takes the request proposed)
    const said = before && !again ? null : (before ?? messages).at(-1);
    const proposing = said?.plan?.suggestion && !hasPlan(said) ? said : null;
    const target = answeredPlan ?? proposing ?? (before ? [...before].reverse().find((message) => message.plan?.steps.some((item) => item.action)) : lastPlanMessage);
    const context = target?.plan.id;
    const made = context ? madeBy(messages, context) : undefined;
    const pending = before ? null : waiting;
    const language = chats.current?.language;
    const hasSummary = Boolean(chats.current?.summary) && (again || !before || before.some(namesChat));
    if (!typed && files.length === 0) return;
    if (!sentFiles) {
      setDraft("");
      setAttachments([]);
    }
    // Lambek is still at work: the message waits its turn
    if (busy && !before) {
      setQueue((current) => [...current, { id: `${Date.now()}-${current.length}`, chatId: chats.currentId, text: typed, files }]);
      return;
    }
    atBottom.current = true;

    if (again) chats.updateMessage(chats.currentId, again, { waiting: false });
    const { chatId } = again ? { chatId: chats.currentId } : chats.addMessage({ role: "user", text: typed, attachments: files, ...(reply ? { quote: { text: quoted, said: reply.said, to: reply.message } } : {}) });

    // The confirmation code of a plan that changes things: run it
    const code = pending?.simulation.confirmationCode;
    if (code && typed.toUpperCase() === code) {
      const { messageId } = chats.addMessage({ role: "lambek", request: typed }, chatId);
      run(chatId, messageId, pending.plan, pending.simulation, code);
      return;
    }

    const { messageId } = chats.addMessage({ role: "lambek", request, ...(again ? { answers: { id: again, text: request } } : {}) }, chatId);

    // Files without a message: what Lambek can read from them
    if (!typed && files.length > 0) {
      const result = await work(chatId, messageId, (files.length === 1 ? doing("Reading {0}", language, files[0].name) : doing("Reading {0} files", language, files.length)), () => lambek("inspect", { paths: files.map((file) => file.path), language, incognito }), (result, _message, ms) => ({
        kind: "files",
        answer: result.answer,
        elapsed: ms,
      }));
      if (result?.language) chats.updateChat(chatId, { language: result.language });
      return;
    }

    const result = await work(chatId, messageId, doing("Reading your request", language), () => lambek("ask", { text: request, context, said: made, language, incognito, chat: chatId }), (result, _message, ms) => {
      // The plan keeps the words of the request that created it
      const title = result.kind === "new" ? request : (target?.title ?? target?.request);
      const spoken = result.language ?? null;
      if (result.kind === "explain") return { kind: "explain", answer: result.answer, language: spoken, elapsed: ms };
      if (result.kind === "run") return { kind: "run", answer: null, language: spoken, elapsed: ms };
      return { kind: result.kind, language: spoken, plan: result, title, elapsed: ms };
    });
    if (!result) return;
    if (result.language) chats.updateChat(chatId, { language: result.language });

    // A yes to a plan: run it, or ask for its code when it cannot be undone
    if (result.kind === "run" && target) {
      const ready = pending?.id === target.id ? pending : null;
      if (ready?.simulation.confirmationCode) {
        const answer = sayIn(result.language ?? language)("Type {0} to confirm.", ready.simulation.confirmationCode);
        chats.updateMessage(chatId, messageId, { answer });
      } else if (ready) {
        run(chatId, messageId, ready.plan, ready.simulation);
      } else {
        chats.updateMessage(chatId, messageId, { plan: target.plan, title: target.title });
        proceed(chatId, messageId, target.plan);
      }
      return;
    }

    // The first task of a chat gives it a short title
    if (!hasSummary && result.status === "Ready" && result.steps?.some((item) => item.action)) {
      chats.updateChat(chatId, { summary: summarize(result) });
    }

    if (result.status === "Ready") proceed(chatId, messageId, result);
  }

  // A reaction to an answer: shown under it, and read by Lambek as the words Unicode gives its emoji. It is never an
  // order (a thumb up under a plan does not run it) and nothing is learned from it; when Lambek has something to say
  // to it (what is wrong, after a thumb down), its words come as an answer. Taken back (emoji null), it is only removed
  async function react(message, emoji) {
    const chatId = chats.currentId;
    chats.updateMessage(chatId, message.id, { reaction: emoji ?? null });
    if (!emoji) return;
    try {
      const result = await lambek("react", { emoji, language: message.plan?.language ?? chats.current?.language ?? uiLanguage });
      // (one it cannot read stays where it is, unanswered, as in any conversation)
      if (result?.answer && result.act !== "unknown") {
        atBottom.current = true;
        chats.addMessage({ role: "lambek", kind: "reaction", answer: result.answer, reactionTo: message.id }, chatId);
      }
    } catch {
      // (the engine could not read it: the reaction stays shown, nothing else)
    }
  }

  // An edited request: the old one and what followed go, Lambek works on the new words in their place
  function editRequest(messageId, text, files) {
    const index = messages.findIndex((message) => message.id === messageId);
    if (index < 0 || busy) return;
    const before = messages.slice(0, index);
    const chatId = chats.currentId;
    chats.truncateFrom(chatId, messageId);
    // The chat was named after a plan that goes away: it takes the name of the next one
    if (!before.some(namesChat)) chats.updateChat(chatId, { summary: null, ...(before.length === 0 ? { title: text } : {}) });
    ask(text, files, before);
  }

  function pickExample(text) {
    setDraft(text);
    setFocusToken((token) => token + 1);
  }

  // The question of Lambek that waits, at the top of the box one writes in: what a yes would do, and the choices. What is
  // written under them answers otherwise (onSay), when the question is more than yes or no
  const questionKeys = useRef(null);
  const [coding, setCoding] = useState(null);
  const dismiss = (message, note) => chats.updateMessage(chats.currentId, message.id, { dismissed: true, ...(note ? { note } : {}) });
  function questionNow() {
    if (busy) return null;
    const spoken = languageOf(waiting ?? (choosing ?? asking ?? granting)?.message, chats.current?.language);
    const say = sayIn(spoken);
    const otherwise = say("Or write your answer…");
    if (waiting) {
      const code = coding === waiting.id ? waiting.simulation.confirmationCode : null;
      return {
        spoken,
        placeholder: code ? say("Type {0} to confirm.", code) : t("Write a message…"),
        box: (
          <Decision
            key={waiting.id}
            keys={questionKeys}
            simulation={waiting.simulation}
            onRun={() => run(chats.currentId, waiting.id, waiting.plan, waiting.simulation)}
            onCode={() => {
              setCoding(waiting.id);
              setFocusToken((token) => token + 1);
            }}
            onCancel={() => chats.updateMessage(chats.currentId, waiting.id, { cancelled: true, note: say("Cancelled. Nothing was changed.") })}
          />
        ),
      };
    }
    if (choosing) {
      const { message, step } = choosing;
      const own = step.offers.find((offer) => offer.default);
      const skip = own ? () => pick(choosing, own, true) : null;
      return {
        spoken,
        placeholder: otherwise,
        onSkip: skip,
        onSay: (text) => {
          // (a question for one server: what is written is the value for that server alone, checked again)
          const server = step.offers.find((offer) => offer.server);
          if (server) {
            setDraft("");
            return pick(choosing, { ...server, label: text.trim(), value: text.trim(), default: false });
          }
          dismiss(message);
          ask(text);
        },
        box: (
          <Choice
            key={message.id}
            keys={questionKeys}
            question={step.questions[0] ?? message.plan.questions?.[0]}
            choices={step.offers.map((offer) => offer.label)}
            quiet
            onSkip={skip}
            onPick={(index) => pick(choosing, step.offers[index])}
          />
        ),
      };
    }
    // A proposal: yes sends it, no leaves everything as it is
    if (asking) {
      return {
        spoken,
        placeholder: otherwise,
        onSay: (text) => {
          dismiss(asking.message);
          ask(text);
        },
        box: (
          <Choice
            key={`question-${asking.message.id}`}
            keys={questionKeys}
            question={asking.question}
            choices={[say("Yes"), say("No")]}
            onPick={(index) => {
              dismiss(asking.message);
              if (index === 0) ask(say("Yes"), []);
            }}
            onCancel={() => dismiss(asking.message)}
          />
        ),
      };
    }
    // A folder Lambek may not work in yet: asked for, for good, or not given (nothing is read then)
    if (granting) {
      const one = granting.folders.length === 1;
      const refuse = () => dismiss(granting.message, say("Access refused. Nothing was read or changed."));
      return {
        spoken,
        placeholder: t("Write a message…"),
        box: (
          <Choice
            key={`access-${granting.message.id}`}
            keys={questionKeys}
            question={one ? say("Allow Lambek in {0} and its contents?", granting.folders[0]) : say("Allow Lambek in these folders and their contents?")}
            lines={one ? [] : granting.folders}
            choices={[one ? say("Always for this folder") : say("Always for these folders"), say("No")]}
            onPick={(index) => (index === 0 ? grant(granting) : refuse())}
            onCancel={refuse}
          />
        ),
      };
    }
    return null;
  }
  // (what the question says is in the language of the conversation, as the answers are)
  const asked = questionNow();

  // All that waits under the conversation, then the draft if there is one, go now, together (Ctrl+Enter in the box, or its
  // button)
  function sendWaitingNow() {
    const ids = new Set(waitingUnder.map((item) => item.id));
    const texts = [...waitingUnder.map((item) => item.text), draft].filter((line) => line.trim());
    const files = [...waitingUnder.flatMap((item) => item.files), ...attachments];
    setQueue((current) => current.filter((item) => !ids.has(item.id)));
    setDraft("");
    setAttachments([]);
    sendNow(texts.join("\n"), files);
  }

  const composerFor = (compact) => (
    <Composer
      compact={compact}
      text={draft}
      onText={setDraft}
      busy={busy}
      onStop={stop}
      attachments={attachments}
      onAttach={addAttachments}
      onDetach={(path) => setAttachments((current) => current.filter((file) => file.path !== path))}
      onSend={compact && asked?.onSay && attachments.length === 0 ? asked.onSay : ask}
      waiting={waitingUnder.length}
      onSendNow={sendWaitingNow}
      onInsert={(text) => {
        setDraft(text);
        setFocusToken((token) => token + 1);
      }}
      onTools={openConnectors}
      focusToken={focusToken}
      placeholder={compact && asked ? asked.placeholder : t("Write a message…")}
      question={compact && asked ? <Talk value={asked.spoken}>{asked.box}</Talk> : null}
      questionKeys={questionKeys}
      onSkip={compact ? asked?.onSkip : null}
      skipLabel={asked ? sayIn(asked.spoken)("Skip") : null}
    />
  );

  const isHome = messages.length === 0;

  const pinned = !incognito && sidebarOpen;
  const peeking = !incognito && !sidebarOpen && peek;

  const menu = [
    {
      label: t("File"),
      items: [
        { label: t("New chat"), keys: "Ctrl+N", onSelect: newChat },
        { label: incognito ? t("Leave incognito") : t("New incognito chat"), keys: "Ctrl+Shift+N", onSelect: toggleIncognito },
        { separator: "exit" },
        { label: { windows: t("Exit"), mac: t("Quit Lambek"), linux: t("Quit") }[platform], keys: platform === "windows" ? "Alt+F4" : "Ctrl+Q", onSelect: () => closeWindow() },
      ],
    },
    {
      label: t("Edit"),
      items: [
        { label: t("Undo"), keys: "Ctrl+Z", onSelect: () => editCommand("undo") },
        { label: t("Redo"), keys: platform === "mac" ? "Ctrl+Shift+Z" : "Ctrl+Y", onSelect: () => editCommand("redo") },
        { separator: "clipboard" },
        { label: t("Cut"), keys: "Ctrl+X", onSelect: () => editCommand("cut") },
        { label: t("Copy"), keys: "Ctrl+C", onSelect: () => editCommand("copy") },
        { label: t("Paste"), keys: "Ctrl+V", onSelect: () => editCommand("paste") },
        { label: t("Select all"), keys: "Ctrl+A", onSelect: () => editCommand("selectAll") },
      ],
    },
    {
      label: t("View"),
      items: [
        { label: sidebarOpen ? t("Hide sidebar") : t("Show sidebar"), keys: "Ctrl+B", onSelect: () => setSidebarOpen(!sidebarOpen) },
        { separator: "zoom" },
        { label: t("Zoom in"), keys: "Ctrl+=", onSelect: () => zoomBy(1) },
        { label: t("Zoom out"), keys: "Ctrl+-", onSelect: () => zoomBy(-1) },
        { label: t("Actual size"), keys: "Ctrl+0", onSelect: () => setZoom(1) },
        { separator: "screen" },
        { label: platform === "mac" ? t("Enter full screen") : t("Full screen"), keys: platform === "mac" ? "Control+Ctrl+F" : "F11", onSelect: () => toggleFullscreen().catch(() => {}) },
      ],
    },
    {
      label: t("Go"),
      items: [
        { label: t("Back"), keys: platform === "mac" ? "Ctrl+[" : "Alt+Left", disabled: !canGo.back, onSelect: () => go(-1) },
        { label: t("Forward"), keys: platform === "mac" ? "Ctrl+]" : "Alt+Right", disabled: !canGo.forward, onSelect: () => go(1) },
        { separator: "history" },
        { label: t("Previous chat"), keys: "Ctrl+Shift+Tab", disabled: chats.chats.length < 2, onSelect: () => goChat(-1) },
        { label: t("Next chat"), keys: "Ctrl+Tab", disabled: chats.chats.length < 2, onSelect: () => goChat(1) },
        { separator: "search" },
        {
          label: t("Search chats"),
          keys: "Ctrl+K",
          onSelect: () => {
            setSidebarOpen(true);
            setTimeout(() => search.current?.focus(), 0);
          },
        },
      ],
    },
    {
      label: t("Help"),
      items: [
        {
          label: t("Welcome"),
          onSelect: () => {
            openWelcome();
            setWelcome(true);
          },
        },
        { label: t("Keyboard shortcuts"), onSelect: () => setDialog("keys") },
        { label: t("About Lambek"), onSelect: () => setDialog("about") },
      ],
    },
  ];

  if (welcome) {
    return (
      <Welcome
        theme={theme.preference}
        onTheme={theme.choose}
        color={theme.color}
        onColor={theme.chooseColor}
        onClose={() => setWelcome(false)}
      />
    );
  }

  if (opening) {
    return (
      <div className="app opening">
        <header className="titlebar" data-tauri-drag-region>
          <span className="titlebar-title" data-tauri-drag-region />
          <WindowControls />
        </header>
        <div className="opening-mark" role="status">
          <span className="wordmark status-word">Lambek</span>
        </div>
      </div>
    );
  }

  return (
    <div className={`app ${pinned ? "with-sidebar" : ""} ${peeking ? "peeking" : ""} ${incognito ? "incognito" : ""}`}>
      <header className="titlebar" data-tauri-drag-region>
        {incognito ? (
          <span className="incognito-title">
            <GhostNodes size={16} /> {t("Incognito")}
          </span>
        ) : (
          <div className="titlebar-start" data-tauri-drag-region>
            <AppMenu sections={menu} />
            <button
              className="icon-button"
              onClick={() => {
                setSidebarOpen(!sidebarOpen);
                setPeek(false);
              }}
              onMouseEnter={() => peekSidebar(true)}
              onMouseLeave={() => peekSidebar(false)}
              data-tip={sidebarOpen ? t("Hide sidebar") : t("Show sidebar")}
              data-keys={keyLabel("Ctrl+B")}
              aria-label={sidebarOpen ? t("Close sidebar") : t("Open sidebar")}
            >
              <PanelLeft size={16} />
            </button>
            <button className="icon-button" onClick={() => go(-1)} disabled={!canGo.back} data-tip={t("Back")} data-keys={BACK_KEYS} aria-label={t("Back")}>
              <ArrowLeft size={16} />
            </button>
            <button className="icon-button" onClick={() => go(1)} disabled={!canGo.forward} data-tip={t("Forward")} data-keys={FORWARD_KEYS} aria-label={t("Forward")}>
              <ArrowRight size={16} />
            </button>
          </div>
        )}
        <span className="titlebar-title" data-tauri-drag-region />
        {incognito ? (
          <button className="icon-button" onClick={toggleIncognito} data-tip={t("Leave incognito")} data-keys={keyLabel("Ctrl+Shift+N")} aria-label={t("Leave incognito")}>
            <X size={16} />
          </button>
        ) : (
          isHome && (
            <button className="icon-button" onClick={toggleIncognito} data-tip={t("Incognito")} data-keys={keyLabel("Ctrl+Shift+N")} aria-label={t("Incognito")}>
              <GhostNodes size={16} />
            </button>
          )
        )}
        <WindowControls />
      </header>

      {!incognito && !sidebarOpen && <div className="edge" onMouseEnter={() => peekSidebar(true)} onMouseLeave={() => peekSidebar(false)} />}

      {!incognito && (
        <Sidebar
          onEnter={() => peekSidebar(true)}
          onLeave={() => peekSidebar(false)}
          onNew={newChat}
          onTools={openConnectors}
          chats={chats.chats}
          currentId={chats.currentId}
          searchRef={search}
          onOpen={(id) => {
            chats.open(id);
            setPeek(false);
          }}
          onRemove={chats.removeChat}
          onUpdate={chats.updateChat}
          account={{
            name: PROFILE.name,
            onSettings: () => setDialog("settings"),
            settingsKey: keyLabel("Ctrl+,"),
            onShortcuts: () => setDialog("keys"),
            shortcutsKey: keyLabel("Ctrl+/"),
            onAbout: () => setDialog("about"),
          }}
        />
      )}

      <main className="main">
        {/* The header of a chat: its name; a click renames it, the arrow opens its menu */}
        {!isHome && <div className="chat-bar">{!incognito && chats.current && <ChatHeading chat={chats.current} onUpdate={chats.updateChat} onRemove={chats.removeChat} />}</div>}

        {isHome ? (
            <Home
              incognito={incognito}
              categories={categories}
              engineError={engine && !engine.ok ? engine.error : null}
              onExample={pickExample}
            >
              {composerFor(false)}
            </Home>
          ) : (
            <section className="conversation" ref={conversation} onScroll={followScroll}>
              <Selection
                page={conversation}
                onReply={(quote, text, files) => ask(text, files ?? [], null, quote)}
              />
              {/* (read aloud by a screen reader as it grows, the newest only) */}
              <div className="turns" role="log" aria-label={t("Conversation")}>
                {messages.map((message, index) => {
                  if (message.role === "user") {
                    return <Request key={message.id} message={message} busy={busy} onEdit={(text, files) => editRequest(message.id, text, files)} />;
                  }
                  return (
                    <Answer
                      key={message.id}
                      message={message}
                      before={message.kind === "edit" ? messages.slice(0, index).reverse().find((item) => item.plan?.steps?.some((step) => step.action))?.plan : null}
                      onReact={message.busy ? null : react}
                      asked={asking?.message.id === message.id}
                      chatLanguage={chats.current?.language}
                    />
                  );
                })}
                {/* What was sent while Lambek works: messages that wait their turn */}
                {waitingUnder.map((item, index) => (
                  <WaitingRequest
                    key={item.id}
                    item={item}
                    last={index === waitingUnder.length - 1}
                    onEdit={() => editWaiting(item)}
                    onSendNow={sendWaitingNow}
                    onRemove={() => setQueue((current) => current.filter((other) => other.id !== item.id))}
                  />
                ))}
                <div className="turns-end" />
              </div>
            </section>
          )}

        {!isHome ? (
          <footer className="dock">
            {composerFor(true)}
          </footer>
        ) : (
          <span />
        )}
      </main>

      {dialog === "settings" && (
        <Settings
          theme={theme.preference}
          onTheme={theme.choose}
          color={theme.color}
          onColor={theme.chooseColor}
          textSize={textSize}
          textSizes={TEXT_SIZES}
          onTextSize={setTextSize}
          onClose={() => setDialog(null)}
        />
      )}

      {dialog === "connectors" && <Connectors categories={categories} onChanged={loadCategories} onClose={() => setDialog(null)} />}

      {dialog === "about" && <About onClose={() => setDialog(null)} />}

      {dialog === "keys" && (
        <Dialog title={t("Keyboard shortcuts")} onClose={() => setDialog(null)}>
          <dl className="facts keys">
            {SHORTCUTS.map(([keys, action]) => (
              <Fragment key={keys}>
                <dt>
                  <kbd>{keyLabel(keys)}</kbd>
                </dt>
                <dd>{action}</dd>
              </Fragment>
            ))}
          </dl>
        </Dialog>
      )}

      <Toast />
      {textMenu && <PointMenu at={textMenu.at} items={textMenu.items} onClose={() => setTextMenu(null)} />}

      {dragging && (
        <div className="drop">
          <Upload size={18} />
          <span>{t("Drop files here")}</span>
        </div>
      )}
    </div>
  );
}
