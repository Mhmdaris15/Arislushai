// What a summary asks for and how the reply is read, whichever provider writes it.

class Summary {
  const Summary({required this.title, required this.text});

  final String title;

  /// Bullets, one per line, starting with "- ".
  final String text;
}

/// Languages a summary can be written in.
const kSummaryLanguages = ['English', 'Indonesian', 'Russian'];

/// The instructions for summarizing a lecture transcript (ported from the Kotlin app).
String summarySystemPrompt(String language) =>
    'You summarize university lectures and seminars. The input is an automatic speech-recognition transcript in '
    'Russian; it can contain recognition errors, missing punctuation and filler words. Do not invent facts that are '
    'not in the transcript, and skip passages that are unclear. Write in $language. Reply in exactly this format and '
    'nothing else:\n'
    'TITLE: <a specific title of 3 to 8 words>\n'
    'SUMMARY:\n- <bullet>\n'
    'Use 3 to 8 bullets covering the main topics and arguments, key terms with a short explanation, important numbers, '
    'dates and names, and any assignments, deadlines or exam hints. If the transcript is too short or unclear, say so '
    'in one bullet.';

/// The first summary sends the transcript; later ones send the summary so far and only what is new, so a long lecture
/// never resends everything.
String summaryRequest({required String transcript, required String? previous}) =>
    previous == null || previous.trim().isEmpty
    ? 'Transcript:\n$transcript'
    : 'Current summary of the recording so far:\n$previous\n\nNew transcript since that summary:\n$transcript\n\n'
          'Update the summary so it covers the whole recording, keeping it concise.';

Summary parseSummary(String reply) {
  // Models often wrap the labels in markdown bold, before and/or after the colon.
  final title =
      RegExp(
        r'^\s*\**TITLE\**\s*:\**\s*(.+)$',
        multiLine: true,
        caseSensitive: false,
      ).firstMatch(reply)?.group(1)?.replaceAll(RegExp(r'''^[\s*"«»]+|[\s*"«»]+$'''), '') ??
      '';
  final body =
      RegExp(r'SUMMARY\**\s*:\**\s*(.*)$', caseSensitive: false, dotAll: true).firstMatch(reply)?.group(1)?.trim() ??
      reply.trim();
  final fallback = body.split('\n').first.replaceFirst(RegExp(r'^[\s*\-]+'), '');
  final t = title.isNotEmpty ? title : fallback;
  return Summary(title: t.length > 80 ? t.substring(0, 80) : t, text: body);
}
