import 'package:material_ui/material_ui.dart';
import '../../l10n/l10n.dart';
import '../../widgets/coral_header.dart';
import '../../access/feature_gate.dart';
import 'basket_view.dart';
import '../../navigation/tab_pages.dart';

Future<void> openBasket(BuildContext context) async => openTabPage<void>(context, (_) => const BasketScreen());

class BasketScreen extends StatelessWidget {
  const BasketScreen({super.key});
  @override
  Widget build(BuildContext context) => FeatureGate(
    capability: 'basket.view',
    builder: (_) => Scaffold(
      body: Column(
        children: [
          CoralHeader(title: context.budgetL10n.myBasket),
          const Expanded(child: BasketView()),
        ],
      ),
    ),
  );
}
