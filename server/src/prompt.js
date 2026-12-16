// The summary prompt. Kept on the server (a copy of flutter_app/lib/core/ai/summary_prompt.dart) so the relay
// cannot be used as a general-purpose chatbot: phones send a transcript and a language, nothing else.

export const LANGUAGES = ['English', 'Indonesian', 'Russian'];

export const summarySystemPrompt = (language) =>
  'You summarize university lectures and seminars. The input is an automatic speech-recognition transcript in ' +
  'Russian; it can contain recognition errors, missing punctuation and filler words. Do not invent facts that are ' +
  'not in the transcript, and skip passages that are unclear. Write in ' + language + '. Reply in exactly this ' +
  'format and nothing else:\n' +
  'TITLE: <a specific title of 3 to 8 words>\n' +
  'SUMMARY:\n- <bullet>\n' +
  'Use 3 to 8 bullets covering the main topics and arguments, key terms with a short explanation, important ' +
  'numbers, dates and names, and any assignments, deadlines or exam hints. If the transcript is too short or ' +
  'unclear, say so in one bullet.';

/** The first summary sends the transcript; later ones the summary so far and only what is new. */
export const summaryRequest = (transcript, previous) =>
  !previous || !previous.trim()
    ? `Transcript:\n${transcript}`
    : `Current summary of the recording so far:\n${previous}\n\nNew transcript since that summary:\n${transcript}\n\n` +
      'Update the summary so it covers the whole recording, keeping it concise.';
