// The language of the conversation. The menus and the settings are in the language of the app (t); all that Lambek says
// in a chat, its questions, their choices, its tables and what it is doing, is in the language of the message it
// answers (say), whatever the language of the app
import { createContext, useContext } from "react";
import { language, sayIn } from "./i18n.js";

export const Talk = createContext(language);

export function useSay() {
  return sayIn(useContext(Talk));
}

// The language of an answer: its plan's, or else the one of the chat
export function languageOf(message, chat) {
  return message?.language ?? message?.plan?.language ?? message?.plan?.steps?.find((step) => step.language)?.language ?? chat ?? language;
}
