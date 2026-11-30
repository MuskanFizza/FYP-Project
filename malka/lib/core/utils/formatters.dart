class Formatters {
  // Converts seconds (e.g., 456) into "07:36" for Quiz Timer & Quiz Results
  static String formatTimer(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  // Converts bytes into readable file sizes ("2.4 MB") for Material cards
  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  // Returns topic mastery status matching your backend analytics rules
  static String getTopicStatus(double percentage) {
    if (percentage >= 75.0) return 'Strong';
    if (percentage < 65.0) return 'Needs Revision';
    return 'Average';
  }
}