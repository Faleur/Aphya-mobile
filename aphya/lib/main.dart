import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:responsive_framework/responsive_framework.dart';

import 'api/cart.dart';
import 'api/session.dart';
import 'components/aphya_logo.dart';
import 'models/user_role.dart';
import 'utils/altgr_input.dart';
import 'utils/app_theme.dart';
import 'utils/responsive.dart';
import 'views/auth/login_view.dart';
import 'views/doctor/doctor_views.dart';
import 'views/main_shell.dart';
import 'views/onboarding/onboarding_view.dart';
import 'views/pharmacy/pharmacy_views.dart';
import 'views/pro/pro_home_view.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  enableAltGrInput();
  runApp(AphyaApp(session: Session()..restore()));
}

class AphyaApp extends StatelessWidget {
  AphyaApp({super.key, required this.session, Cart? cart})
    : cart = cart ?? (Cart()..load()) {
    // Le panier suit le compte connecté : retiré du téléphone à la déconnexion,
    // il reste enregistré dans le compte.
    void follow() {
      if (session.isRestoring) return;
      final user = session.user;
      this.cart
        ..api = user?.role == UserRole.patient ? session.api : null
        ..bindOwner(user?.id);
    }

    session.addListener(follow);
    follow();
  }

  final Session session;

  /// Panier du patient (gardé sur le téléphone).
  final Cart cart;

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: session,
      child: CartScope(
        cart: cart,
        child: MaterialApp(
          title: 'APHYA',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          // Toute l'application en français (calendriers, boutons système…).
          locale: const Locale('fr'),
          supportedLocales: const [Locale('fr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          // Barre d'état sombre par défaut : la connexion la met en blanc, et elle
          // le restait en revenant à l'accueil après l'ajout d'un compte.
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.dark,
            child: ResponsiveBreakpoints.builder(
              breakpoints: AppResponsive.breakpoints,
              child: child!,
            ),
          ),
          home: const _Gate(),
        ),
      ),
    );
  }
}

/// Choisit l'écran selon la session : connexion, espace patient ou espace professionnel.
/// Au lancement, l'écran de démarrage animé reste au moins le temps d'un battement.
class _Gate extends StatefulWidget {
  const _Gate();

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  static const _minSplash = Duration(milliseconds: 1500);
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(_minSplash, () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user;
    final Widget page;
    if (session.isRestoring || !_splashDone) {
      page = const AphyaSplash(key: ValueKey('splash'));
    } else if (user == null) {
      page = const LoginView(key: ValueKey('login'));
    } else {
      page = KeyedSubtree(
        // Changer de compte reconstruit tout l'espace (onglets, données).
        key: ValueKey('home-${user.role.code}-${user.isApproved}-${user.id}'),
        child: switch (user.role) {
          UserRole.patient => const MainShell(),
          UserRole.doctor ||
          UserRole.pharmacy when !user.isApproved => const OnboardingView(),
          UserRole.doctor => const DoctorShell(),
          UserRole.pharmacy => const PharmacyShell(),
          UserRole.bloodBank || UserRole.emergency => const ProHomeView(),
        },
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.98, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: page,
    );
  }
}
