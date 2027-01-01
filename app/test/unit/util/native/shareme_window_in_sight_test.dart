import 'package:localsend_app/util/native/win_window.dart';
import 'package:test/test.dart';

// How much of a window is left below other windows, and where it goes if its display is gone.

const WinRect _window = (left: 100, top: 100, right: 1100, bottom: 900);

int _area(List<WinRect> parts) => parts.fold(0, (sum, r) => sum + (r.right - r.left) * (r.bottom - r.top));

void main() {
  final whole = _area([_window]);

  test('A window beside it covers nothing', () {
    expect(cutOut([_window], (left: 1100, top: 0, right: 1500, bottom: 1000)), [_window]);
    expect(cutOut([_window], (left: 0, top: 900, right: 1500, bottom: 1000)), [_window]);
  });

  test('A larger one covers all of it', () {
    expect(cutOut([_window], (left: 0, top: 0, right: 1920, bottom: 1080)), isEmpty);
    expect(cutOut([_window], _window), isEmpty);
  });

  test('One in the middle leaves a frame', () {
    final rest = cutOut([_window], (left: 200, top: 200, right: 1000, bottom: 800));
    expect(rest, hasLength(4));
    expect(_area(rest), whole - 800 * 600);
  });

  test('Two that overlap are not counted twice', () {
    final rest = cutOut(cutOut([_window], (left: 0, top: 0, right: 600, bottom: 1000)), (left: 400, top: 0, right: 850, bottom: 1000));
    expect(_area(rest), 250 * 800);
  });

  test('A corner', () {
    final rest = cutOut([_window], (left: 0, top: 0, right: 600, bottom: 500));
    expect(_area(rest), whole - 500 * 400);
  });

  group('On a display that is left', () {
    const WinRect screen = (left: 0, top: 0, right: 1920, bottom: 1040);

    test('It comes in from the side it was on, as large as it was', () {
      expect(movedInto((left: 2500, top: 200, right: 3500, bottom: 1000), screen), (left: 920, top: 200, right: 1920, bottom: 1000));
      expect(movedInto((left: -1500, top: -300, right: -500, bottom: 500), screen), (left: 0, top: 0, right: 1000, bottom: 800));
    });

    test('One that is too large is made to fit', () {
      expect(movedInto((left: 2000, top: 0, right: 5000, bottom: 2000), screen), screen);
    });

    test('One that is there already stays', () {
      expect(movedInto(_window, screen), _window);
    });
  });
}
