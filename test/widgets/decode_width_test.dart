import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/presentation/decode_width.dart';

void main() {
  testWidgets('decodes at the shown width in physical pixels', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 3),
        child: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(decodeWidth(context, 360), 1080);
    expect(decodeWidth(context, 40.2), 121);
    expect(decodeWidth(context, double.infinity), isNull);
    expect(decodeWidth(context, 0), isNull);
  });
}
