import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'services/settings.dart';
import 'ui/screens/splash_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/common.dart';
import 'ui/widgets/focusable.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  AppSettings.instance.load();
  // Aucun élément focalisé du tout : la première touche ramène le focus à l'écran.
  HardwareKeyboard.instance.addHandler(
      (e) => e is KeyDownEvent && FocusManager.instance.primaryFocus == null && TvVerticalNavigator.recover());
  runApp(const CrtvApp());
}

class CrtvApp extends StatelessWidget {
  const CrtvApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CRTV',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // D-pad : flèches = déplacement du focus (même sur le web où elles font défiler par défaut),
      // touche centrale / Entrée / bouton A = OK.
      shortcuts: <ShortcutActivator, Intent>{
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.arrowUp): const DirectionalFocusIntent(TraversalDirection.up),
        const SingleActivator(LogicalKeyboardKey.arrowDown): const DirectionalFocusIntent(TraversalDirection.down),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): const DirectionalFocusIntent(TraversalDirection.left),
        const SingleActivator(LogicalKeyboardKey.arrowRight): const DirectionalFocusIntent(TraversalDirection.right),
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.enter): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.numpadEnter): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
      },
      builder: (context, child) => ScaledCanvas(child: TvVerticalNavigator(child: child!)),
      home: const SplashScreen(),
    );
  }
}
