import 'package:flutter_test/flutter_test.dart';
import 'package:reel_inbox/food.dart';
import 'package:reel_inbox/links.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('reads amounts the way recipes write them', () {
    const amounts = {'2': 2.0, '1.5': 1.5, '1,5': 1.5, '1/2': 0.5, '1 1/2': 1.5, ' 3 ': 3.0};
    amounts.forEach((text, amount) => expect(numberIn(text), amount, reason: text));
    for (final text in ['', 'null', 'a pinch', '2-3', '1/0']) {
      expect(numberIn(text), isNull, reason: text);
    }
  });

  test('writes amounts the way recipes write them', () {
    final amounts = {
      2.0: '2',
      0.5: '½',
      1.5: '1½',
      1 / 3: '⅓',
      0.75: '¾',
      1.99: '2',
      0.05: '0.05',
      1.4: '1.4',
      333.3: '333',
    };
    amounts.forEach((amount, text) => expect(spoken(amount), text));
    expect('${const Ingredient('flour', amount: 1, unit: 'cup').times(1.5)}', '1½ cup flour');
    expect('${const Ingredient('salt').times(3)}', 'salt');
  });

  test('finds the waiting time in a step', () {
    expect(waitIn('Bake for 20-25 minutes at 200 C'), const Duration(minutes: 20));
    expect(waitIn('Rest 1 hour'), const Duration(hours: 1));
    expect(waitIn('Fry 30 sec'), const Duration(seconds: 30));
    expect(waitIn('10 منٹ پکائیں'), const Duration(minutes: 10));
    expect(waitIn('Add 2 eggs'), isNull);
  });

  test('the shopping list adds up, ticks off and survives a restart', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final list = ShoppingList();
    const onions = Ingredient('Onion', amount: 2), oil = Ingredient('Oil', amount: 1, unit: 'tbsp');
    await list.add([onions, oil, const Ingredient('Salt')], from: 'Curry');
    await list.add([
      const Ingredient('onion', amount: 1),
      const Ingredient('Oil', amount: 1, unit: 'cup'), // another unit cannot be added up
      const Ingredient('Salt'),
    ], from: 'Soup');
    expect(
      [for (final item in list.items) '${item.what}'],
      ['3 Onion', '1 tbsp Oil', 'Salt', '1 cup Oil'],
    );
    expect(list.items.first.from, 'Curry · Soup');

    await list.tick(list.items.first);
    expect(list.left, 3);
    final again = ShoppingList();
    await again.load();
    expect('${again.items.last.what}', '3 Onion'); // bought things go to the end
    expect(again.asText('Shopping list'), 'Shopping list\n- 1 tbsp Oil\n- Salt\n- 1 cup Oil');
    // A bought onion is gone from the kitchen plan, so a new one starts again.
    await again.add([onions]);
    expect(again.left, 4);
    await again.clearBought();
    expect(again.items, hasLength(4));
  });

  test('knows the links people share, and drops what tracks them', () {
    const links = {
      'Look https://www.instagram.com/reel/DC_zpM2A1vW/?igsh=x': (Site.instagram, 'DC_zpM2A1vW'),
      'https://youtu.be/9hE5-98ZeCg?si=abc': (Site.youtube, 'yt_9hE5-98ZeCg'),
      'https://youtube.com/shorts/9hE5-98ZeCg?feature=share': (Site.youtube, 'yt_9hE5-98ZeCg'),
      'https://m.youtube.com/watch?app=x&v=9hE5-98ZeCg&t=3': (Site.youtube, 'yt_9hE5-98ZeCg'),
      'https://vm.tiktok.com/ZMabc123/ see': (Site.tiktok, 'tt_ZMabc123'),
      'https://www.tiktok.com/@a.b/video/6718335390845095173?x=1': (
        Site.tiktok,
        'tt_6718335390845095173',
      ),
      'https://www.facebook.com/reel/123456': (Site.facebook, 'fb_123456'),
      'https://www.facebook.com/watch/?v=789': (Site.facebook, 'fb_789'),
      'https://fb.watch/aB-c_1/': (Site.facebook, 'fb_aB-c_1'),
    };
    links.forEach((text, wanted) {
      final link = findLink(text)!;
      expect((link.site, link.code), wanted, reason: text);
      expect('${link.address}', isNot(contains('si=')));
    });
    for (final text in ['', 'hello', 'https://youtube.com/@name', 'https://evil.com/youtu.be/']) {
      expect(findLink(text), isNull, reason: text);
    }
  });
}
