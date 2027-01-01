#ifndef RUNNER_SHAREME_CLIPBOARD_H_
#define RUNNER_SHAREME_CLIPBOARD_H_

#include <cstdint>

// Shuttle: puts files on the clipboard, ready to be pasted (called from Dart,
// clipboard_files.dart).
//
// |files| are full paths, each ended by a null character, the last one by two.
// |picture| is the path of the only file if it is a picture, or null: it is
// offered as a picture as well.
// Returns 1 if they are on the clipboard.
extern "C" __declspec(dllexport) int32_t ShuttleCopyFiles(
    const wchar_t* files, const wchar_t* picture);

#endif  // RUNNER_SHAREME_CLIPBOARD_H_
