#ifndef RUNNER_SHAREME_THREADS_H_
#define RUNNER_SHAREME_THREADS_H_

// Shuttle: in the tray it is as quick as with an open window.
//
// Windows 11 runs programs without a visible window slowly, on the small cores
// that save power, together with everything else that runs in the background.
// Shuttle waits there for something to arrive, and then has to show it at once.
// Measured on a notebook on the mains, its large cores mostly idle: a photo was
// ready after 170 to 420 ms instead of 15 to 40, and a popup lost a third of the
// pictures of its slide, at worst three quarters.
//
// It costs next to nothing: while nothing arrives there is hardly any work (0.8 %
// of one core over nine hours).
//
// To be called as early as possible.
void RunAtFullSpeed();

// A popup comes at once, even if the computer is busy.
//
// Flutter wants pages built with a priority above normal, like they are drawn
// (WindowsPlatformThreadPrioritySetter in the engine). Now that it builds them
// on the thread of the window, nobody sets it there, and until a popup can be
// seen this thread and the one that draws have to wait for each other a dozen
// times. With all processors in use it took 1.6 s, 0.14 s of which was work.
//
// To be called on the thread of the window.
void LiftPageThread();

// Pictures load as promptly as everything else.
//
// Flutter loads them on a thread of its own, to which it gives a lower priority
// than to the others. While something else keeps the computer busy, even a
// program with the lowest priority there is, Windows lets such a thread wait:
// a photo that takes 20 ms came after 2 to 24 seconds (Windows 11, 4 fast and 4
// small cores). With normal priority it gets its turn like the rest. Firefox
// did the same for its workers (Mozilla bug 1563950).
//
// To be called once the engine is running: its threads are there by then. Does
// its work in the background.
void LiftPictureThread();

#endif  // RUNNER_SHAREME_THREADS_H_
