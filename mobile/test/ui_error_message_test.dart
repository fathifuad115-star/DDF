import 'package:daftari_mobile/presentation/ui_error_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('preserves actionable validation messages', () {
    expect(uiErrorMessage(FormatException('المبلغ غير صالح')), 'المبلغ غير صالح');
  });

  test('hides unexpected exception details', () {
    expect(
      uiErrorMessage(Exception('internal server detail')),
      'تعذر إكمال العملية. تحقق من البيانات أو الاتصال ثم حاول مرة أخرى.',
    );
  });
}
