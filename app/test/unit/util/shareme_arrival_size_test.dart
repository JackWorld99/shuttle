import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/widget/shareme/arrival/arrival.dart';

// How large the popup opens. That is decided once: it doesn't change any more when a photo shows up later.

void main() {
  Size size({double? shape, int count = 1, bool staged = false, ArrivalPace? pace}) => arrivalSize(
    PictureArrival(
      pictures: List.filled(math.min(count, PictureArrival.strips), null),
      count: count,
      shape: shape,
      staged: staged,
      pace: pace,
      from: null,
    ),
    textScaler: TextScaler.noScaling,
  );

  test('A photo that is still being read has the room it is going to need', () {
    expect(size(shape: 0.75), const Size(300, 400));
    expect(size(shape: 1.5), const Size(384, 256));
    expect(size(shape: 0.46), const Size(246, 430), reason: 'a screenshot: the buttons need some room, too');
  });

  test('Without a shape it gets the usual one', () {
    expect(size(), stageSize);
    expect(size(count: 5, shape: 0.75), stageSize, reason: 'several lie side by side');
    expect(size(staged: true, shape: 0.75), stageSize, reason: 'it was on screen before');
    expect(size(shape: 0.75, pace: const ArrivalPace(part: 0.3)), stageSize);
  });
}
