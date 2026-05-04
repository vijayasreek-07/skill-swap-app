import 'package:flutter/material.dart';

const kPurple = Color(0xFF6C63FF);
const kPurpleLight = Color(0xFF9C8FFF);
const kPurpleMid = Color(0xFF8B85FF);
const kPink = Color(0xFFFF6584);
const kBg = Colors.white;

const kGradient = LinearGradient(
  colors: [kPurple, kPurpleLight],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

const kAppBarGradient = LinearGradient(
  colors: [kPurple, kPurpleMid],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

BoxDecoration kCardDecor = BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(20),
  boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 12, offset: const Offset(0, 4))],
);

// Gradient AppBar
class GradientAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final bool showBack;

  const GradientAppBar({super.key, required this.title, this.actions, this.showBack = true});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      flexibleSpace: Container(
        decoration: const BoxDecoration(gradient: kAppBarGradient),
      ),
      backgroundColor: Colors.transparent,
      title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      leading: showBack
          ? IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context))
          : null,
      automaticallyImplyLeading: showBack,
      actions: actions,
      elevation: 0,
    );
  }
}

// Gradient Button
class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  const GradientButton({super.key, required this.label, this.onPressed, this.icon, this.height = 52});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: onPressed == null
              ? const LinearGradient(colors: [Colors.grey, Colors.grey])
              : kGradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: onPressed == null ? [] : [BoxShadow(color: kPurple.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))],
        ),
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: icon != null
              ? Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 18), const SizedBox(width: 8), Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))])
              : Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }
}
