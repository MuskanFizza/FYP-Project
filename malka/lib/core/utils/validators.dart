class Validators {
  // Checks if field is empty
  static String? requiredField(String? value, {String fieldName = 'This field'}) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }

  // Validates university email (e.g., 2023-ARID-3861@biit.edu.pk)
  static String? universityEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'University email is required';
    }
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(value.trim())) {
      return 'Enter a valid university email address';
    }
    return null;
  }

  // Validates ARID roll number format (e.g., 2023-ARID-1259)
  static String? aridRollNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Roll number is required';
    }
    final rollRegex = RegExp(r'^\d{4}-ARID-\d{4}$', caseSensitive: false);
    if (!rollRegex.hasMatch(value.trim())) {
      return 'Format must be YYYY-ARID-XXXX';
    }
    return null;
  }

  // Minimum 6-character password check
  static String? password(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    if (value.length < 6) {
      return 'Password must be at least 6 characters';
    }
    return null;
  }
}