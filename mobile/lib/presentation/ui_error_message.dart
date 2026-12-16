/// Converts operation failures into text that is safe to show in the UI.
String uiErrorMessage(Object error) {
  if (error is FormatException && error.message.trim().isNotEmpty) {
    return error.message;
  }
  return 'تعذر إكمال العملية. تحقق من البيانات أو الاتصال ثم حاول مرة أخرى.';
}
