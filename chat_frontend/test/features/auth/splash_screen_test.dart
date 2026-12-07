import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/auth/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  group('SplashBrandView — splash kiểu Zalo', () {
    testWidgets(
      'nền xanh thương hiệu, logo trắng ở giữa, không còn vòng xoay',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: SplashBrandView(),
          ),
        );

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.backgroundColor, AppColors.brandBlue);

        final logo = tester.widget<Image>(find.byType(Image));
        expect((logo.image as AssetImage).assetName, SplashBrandView.logoAsset);
        expect(
          tester.getCenter(find.byType(Image)),
          tester.getCenter(find.byType(Scaffold)),
          reason: 'logo phải nằm giữa để khớp splash native',
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );

    testWidgets('icon thanh trạng thái màu trắng trên nền xanh', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: SplashBrandView(),
        ),
      );

      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
      );
      expect(region.value.statusBarIconBrightness, Brightness.light);
    });

    testWidgets(
      'không tô màu thanh điều hướng hệ thống (tránh dải xanh dưới chân app)',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: SplashBrandView(),
          ),
        );

        final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        );
        expect(region.value.systemNavigationBarColor, isNull);
      },
    );
  });
}
