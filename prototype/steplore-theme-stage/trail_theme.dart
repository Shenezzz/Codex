import 'package:flutter/material.dart';

const trailInk = Color(0xff233e30);
const trailPaper = Color(0xfff4efd9);
const trailIvory = Color(0xfffffdf4);
const trailLeaf = Color(0xffdcebc0);
const trailPeach = Color(0xffffb28d);

ThemeData trailTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: trailInk).copyWith(
    primary: trailInk, onPrimary: trailIvory,
    surface: trailIvory, onSurface: trailInk,
    secondaryContainer: trailLeaf, onSecondaryContainer: trailInk,
    outline: trailInk,
  );
  final base = ThemeData(colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: trailPaper,
    textTheme: base.textTheme.apply(bodyColor: trailInk, displayColor: trailInk).copyWith(
      titleLarge: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: trailInk),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: trailPaper, foregroundColor: trailInk, elevation: 0,
      titleTextStyle: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: trailInk),
    ),
    cardTheme: const CardThemeData(color: trailIvory, elevation: 0),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: trailPaper),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      minimumSize: const Size(48, 44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    )),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      side: const BorderSide(color: trailInk, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    )),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(
      foregroundColor: trailInk,
    )),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: trailIvory,
      surfaceTintColor: Colors.transparent,
      indicatorColor: trailPeach,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: trailInk, width: 1.5),
      ),
      elevation: 0, height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
        color: trailInk, fontSize: 12,
        fontWeight: states.contains(WidgetState.selected) ? FontWeight.w900 : FontWeight.w700,
      )),
    ),
  );
}

class TrailPanel extends StatelessWidget {
  const TrailPanel({
    super.key, required this.child, this.color = trailIvory,
    this.padding = const EdgeInsets.all(14),
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color, border: Border.all(color: trailInk, width: 2),
      borderRadius: BorderRadius.circular(21),
      boxShadow: const [BoxShadow(color: trailInk, offset: Offset(0, 3))],
    ),
    child: child,
  );
}
