import 'package:farkle/app_keys.dart';
import 'package:farkle/notifications/active_game.dart';
import 'package:farkle/notifications/notice_data.dart';
import 'package:farkle/notifications/notice_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _turn = NoticeData(
  screen: 'game',
  gameId: 'g1',
  title: 'À vous de jouer',
  body: 'Votre tour contre Bob.',
);

void main() {
  tearDown(() => activeGameId.value = null);

  test('A-50 pas de bannière pour la partie affichée', () {
    expect(shouldShowBanner(_turn, 'g1'), isFalse);
  });

  test('A-51 bannière pour une autre partie ou ailleurs dans l’appli', () {
    expect(shouldShowBanner(_turn, 'g2'), isTrue);
    expect(shouldShowBanner(_turn, null), isTrue);
    const friend = NoticeData(screen: 'friends', title: "Demande d'ami", body: 'x');
    expect(shouldShowBanner(friend, 'g1'), isTrue);
  });

  test('A-52 lecture des paramètres du lien ouvert par la notification', () {
    final n = NoticeData.fromUri(Uri.parse('https://farkle-jeu.web.app/?screen=game&id=abc'));
    expect(n?.screen, 'game');
    expect(n?.gameId, 'abc');
    expect(NoticeData.fromUri(Uri.parse('https://farkle-jeu.web.app/?screen=table&id=t'))?.tableId, 't');
    expect(NoticeData.fromUri(Uri.parse('https://farkle-jeu.web.app/')), isNull);
  });

  test('A-53 destination selon l’écran demandé', () {
    final r = NoticeRouter();
    expect(r.routeFor(_turn, 'me'), isNotNull);
    expect(r.routeFor(const NoticeData(screen: 'invites'), 'me'), isNotNull);
    expect(r.routeFor(const NoticeData(screen: 'friends'), 'me'), isNotNull);
    expect(r.routeFor(const NoticeData(screen: 'game'), 'me'), isNull);
    expect(r.routeFor(const NoticeData(screen: 'inconnu'), 'me'), isNull);
  });

  testWidgets('A-54 bannière interne affichée puis retirée', (tester) async {
    await tester.pumpWidget(
      MaterialApp(navigatorKey: appNavigatorKey, home: const Scaffold(body: Text('accueil'))),
    );
    final router = NoticeRouter();
    router.onForeground(_turn);
    await tester.pump();
    expect(find.text('À vous de jouer'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('À vous de jouer'), findsNothing);
  });

  testWidgets('A-55 aucune bannière sur la page de la partie concernée', (tester) async {
    await tester.pumpWidget(
      MaterialApp(navigatorKey: appNavigatorKey, home: const Scaffold(body: Text('accueil'))),
    );
    activeGameId.value = 'g1';
    NoticeRouter().onForeground(_turn);
    await tester.pump();
    expect(find.text('À vous de jouer'), findsNothing);
  });
}
