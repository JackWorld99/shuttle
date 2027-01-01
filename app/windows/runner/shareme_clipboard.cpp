// Shuttle: received files on the clipboard.
//
// They are there as files, for Explorer, chats and web pages. A single picture
// is there as a picture too, for programs that only take those (Paint, Word).
// It is decoded once such a program asks for it, so copying costs nothing.
//
// The list of files and the retries follow the pasteboard plugin
// (MixinNetwork/flutter-plugins, Apache 2.0).

#include "shareme_clipboard.h"

#include <windows.h>

#include <process.h>
#include <shlobj.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <algorithm>
#include <cstring>
#include <string>
#include <vector>

#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "windowscodecs.lib")

namespace {

using Microsoft::WRL::ComPtr;

constexpr wchar_t kWindowClass[] = L"SHUTTLE_CLIPBOARD_OWNER";
constexpr UINT kCopy = WM_APP + 1;

// A larger one would take hundreds of megabytes; the file has to do
constexpr uint64_t kMaxPixels = 100'000'000;

struct Request {
  const wchar_t* files;
  const wchar_t* picture;
};

// The picture that is offered along with its file, until something else is
// copied. Only used on the thread of the window that owns the clipboard.
std::wstring g_picture;

// Another program may have it open for a moment
bool OpenClipboardPatiently(HWND owner) {
  for (int attempt = 0; attempt < 20; ++attempt) {
    if (::OpenClipboard(owner)) return true;
    ::Sleep(attempt < 5 ? 5 : 20);
  }
  return false;
}

// If it works, the memory belongs to the clipboard
bool Put(UINT format, HGLOBAL memory) {
  if (memory == nullptr) return false;
  if (::SetClipboardData(format, memory) != nullptr) return true;
  ::GlobalFree(memory);
  return false;
}

HGLOBAL FileList(const wchar_t* files) {
  const wchar_t* end = files;
  while (*end != L'\0') end += wcslen(end) + 1;
  const size_t bytes = (static_cast<size_t>(end - files) + 1) * sizeof(wchar_t);
  HGLOBAL memory = ::GlobalAlloc(GHND, sizeof(DROPFILES) + bytes);
  if (memory == nullptr) return nullptr;
  auto* list = static_cast<DROPFILES*>(::GlobalLock(memory));
  if (list == nullptr) {
    ::GlobalFree(memory);
    return nullptr;
  }
  list->pFiles = sizeof(DROPFILES);
  list->fWide = TRUE;
  std::memcpy(list + 1, files, bytes);
  ::GlobalUnlock(memory);
  return memory;
}

HGLOBAL Number(DWORD value) {
  HGLOBAL memory = ::GlobalAlloc(GHND, sizeof(DWORD));
  if (memory == nullptr) return nullptr;
  if (auto* data = static_cast<DWORD*>(::GlobalLock(memory))) {
    *data = value;
    ::GlobalUnlock(memory);
  }
  return memory;
}

// Phones save photos the way the sensor lies, and note how to turn them.
// WIC mirrors first, then turns.
WICBitmapTransformOptions HowToTurn(IWICBitmapFrameDecode* frame) {
  ComPtr<IWICMetadataQueryReader> metadata;
  if (FAILED(frame->GetMetadataQueryReader(&metadata))) {
    return WICBitmapTransformRotate0;
  }
  PROPVARIANT value;
  ::PropVariantInit(&value);
  USHORT orientation = 1;
  if (SUCCEEDED(metadata->GetMetadataByName(L"System.Photo.Orientation",
                                            &value)) &&
      value.vt == VT_UI2) {
    orientation = value.uiVal;
  }
  ::PropVariantClear(&value);
  const auto turn = [](int options) {
    return static_cast<WICBitmapTransformOptions>(options);
  };
  switch (orientation) {
    case 2:
      return WICBitmapTransformFlipHorizontal;
    case 3:
      return WICBitmapTransformRotate180;
    case 4:
      return WICBitmapTransformFlipVertical;
    case 5:
      return turn(WICBitmapTransformRotate270 |
                  WICBitmapTransformFlipHorizontal);
    case 6:
      return WICBitmapTransformRotate90;
    case 7:
      return turn(WICBitmapTransformRotate90 |
                  WICBitmapTransformFlipHorizontal);
    case 8:
      return WICBitmapTransformRotate270;
    default:
      return WICBitmapTransformRotate0;
  }
}

// The picture as a device-independent bitmap, the way it is meant to be seen
HGLOBAL Picture(const std::wstring& path) {
  ComPtr<IWICImagingFactory> factory;
  ComPtr<IWICBitmapDecoder> decoder;
  ComPtr<IWICBitmapFrameDecode> frame;
  ComPtr<IWICFormatConverter> converted;
  if (FAILED(::CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&factory))) ||
      FAILED(factory->CreateDecoderFromFilename(path.c_str(), nullptr,
                                                GENERIC_READ,
                                                WICDecodeMetadataCacheOnDemand,
                                                &decoder)) ||
      FAILED(decoder->GetFrame(0, &frame))) {
    return nullptr;
  }
  UINT width = 0;
  UINT height = 0;
  if (FAILED(frame->GetSize(&width, &height)) || width == 0 || height == 0 ||
      static_cast<uint64_t>(width) * height > kMaxPixels) {
    return nullptr;
  }
  if (FAILED(factory->CreateFormatConverter(&converted)) ||
      FAILED(converted->Initialize(frame.Get(), GUID_WICPixelFormat32bppPBGRA,
                                   WICBitmapDitherTypeNone, nullptr, 0,
                                   WICBitmapPaletteTypeCustom))) {
    return nullptr;
  }
  ComPtr<IWICBitmapSource> source = converted;
  const WICBitmapTransformOptions turn = HowToTurn(frame.Get());
  if (turn != WICBitmapTransformRotate0) {
    // Turning reads it column by column: without keeping it, the file would be
    // decoded again and again
    ComPtr<IWICBitmap> kept;
    ComPtr<IWICBitmapFlipRotator> turned;
    if (FAILED(factory->CreateBitmapFromSource(
            converted.Get(), WICBitmapCacheOnLoad, &kept)) ||
        FAILED(factory->CreateBitmapFlipRotator(&turned)) ||
        FAILED(turned->Initialize(kept.Get(), turn)) ||
        FAILED(turned->GetSize(&width, &height))) {
      return nullptr;
    }
    source = turned;
  }

  const size_t line = (static_cast<size_t>(width) * 3 + 3) & ~size_t{3};
  HGLOBAL memory =
      ::GlobalAlloc(GHND, sizeof(BITMAPINFOHEADER) + line * height);
  if (memory == nullptr) return nullptr;
  auto* header = static_cast<BITMAPINFOHEADER*>(::GlobalLock(memory));
  if (header == nullptr) {
    ::GlobalFree(memory);
    return nullptr;
  }
  header->biSize = sizeof(BITMAPINFOHEADER);
  header->biWidth = static_cast<LONG>(width);
  header->biHeight = static_cast<LONG>(height);  // the last line comes first
  header->biPlanes = 1;
  header->biBitCount = 24;
  header->biCompression = BI_RGB;
  header->biSizeImage = static_cast<DWORD>(line * height);
  auto* pixels = reinterpret_cast<BYTE*>(header + 1);

  constexpr UINT kLines = 64;
  const UINT stride = width * 4;
  std::vector<BYTE> part(static_cast<size_t>(stride) * kLines);
  bool complete = true;
  for (UINT y = 0; y < height && complete; y += kLines) {
    const UINT lines = std::min(kLines, height - y);
    const WICRect area = {0, static_cast<INT>(y), static_cast<INT>(width),
                          static_cast<INT>(lines)};
    complete = SUCCEEDED(source->CopyPixels(
        &area, stride, static_cast<UINT>(part.size()), part.data()));
    for (UINT i = 0; i < lines && complete; ++i) {
      const BYTE* from = part.data() + static_cast<size_t>(stride) * i;
      BYTE* to = pixels + line * (height - 1 - y - i);
      for (UINT x = 0; x < width; ++x, from += 4, to += 3) {
        // White where it is transparent
        const int white = 255 - from[3];
        to[0] = static_cast<BYTE>(std::min(255, from[0] + white));
        to[1] = static_cast<BYTE>(std::min(255, from[1] + white));
        to[2] = static_cast<BYTE>(std::min(255, from[2] + white));
      }
    }
  }
  ::GlobalUnlock(memory);
  if (complete) return memory;
  ::GlobalFree(memory);
  return nullptr;
}

bool Copy(HWND owner, const Request& request) {
  if (!OpenClipboardPatiently(owner)) return false;
  ::EmptyClipboard();
  g_picture.clear();
  const bool copied = Put(CF_HDROP, FileList(request.files));
  if (copied) {
    // Pasting in Explorer makes a copy, it doesn't move them
    Put(::RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT),
        Number(DROPEFFECT_COPY));
    // They have come straight from the other device, and nothing sends them on
    // by itself. The clipboard history of this PC may keep them.
    Put(::RegisterClipboardFormatW(L"CanUploadToCloudClipboard"), Number(0));
    if (request.picture != nullptr && *request.picture != L'\0') {
      g_picture = request.picture;
      ::SetClipboardData(CF_DIB, nullptr);  // on request, WM_RENDERFORMAT
    }
  }
  ::CloseClipboard();
  return copied;
}

LRESULT CALLBACK OwnerProc(HWND window, UINT message, WPARAM wparam,
                           LPARAM lparam) {
  switch (message) {
    case kCopy:
      return Copy(window, *reinterpret_cast<const Request*>(lparam)) ? 1 : 0;
    case WM_RENDERFORMAT:
      // The clipboard is open already
      if (wparam == CF_DIB && !g_picture.empty()) {
        Put(CF_DIB, Picture(g_picture));
      }
      return 0;
    case WM_DESTROYCLIPBOARD:
      g_picture.clear();
      return 0;
  }
  return ::DefWindowProcW(window, message, wparam, lparam);
}

struct Start {
  HANDLE ready;
  HWND window;
};

// A thread of its own: decoding a photo must not hold up the app's window
unsigned __stdcall OwnerThread(void* argument) {
  const bool com =
      SUCCEEDED(::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED));
  WNDCLASSW window_class = {};
  window_class.lpfnWndProc = OwnerProc;
  window_class.hInstance = ::GetModuleHandleW(nullptr);
  window_class.lpszClassName = kWindowClass;
  ::RegisterClassW(&window_class);
  auto* start = static_cast<Start*>(argument);
  const HWND window =
      ::CreateWindowExW(0, kWindowClass, L"", 0, 0, 0, 0, 0, HWND_MESSAGE,
                        nullptr, window_class.hInstance, nullptr);
  start->window = window;
  ::SetEvent(start->ready);  // |start| is gone after this
  if (window != nullptr) {
    MSG message;
    while (::GetMessageW(&message, nullptr, 0, 0) > 0) {
      ::DispatchMessageW(&message);
    }
  }
  if (com) ::CoUninitialize();
  return 0;
}

// The window that owns the clipboard, for as long as the app runs
HWND Owner() {
  static const HWND owner = [] {
    Start start = {::CreateEventW(nullptr, TRUE, FALSE, nullptr), nullptr};
    if (start.ready == nullptr) return start.window;
    const auto thread = reinterpret_cast<HANDLE>(
        ::_beginthreadex(nullptr, 0, OwnerThread, &start, 0, nullptr));
    if (thread != nullptr) {
      ::WaitForSingleObject(start.ready, INFINITE);
      ::CloseHandle(thread);
    }
    ::CloseHandle(start.ready);
    return start.window;
  }();
  return owner;
}

}  // namespace

int32_t ShuttleCopyFiles(const wchar_t* files, const wchar_t* picture) {
  if (files == nullptr || *files == L'\0') return 0;
  const HWND owner = Owner();
  if (owner == nullptr) return 0;
  const Request request = {files, picture};
  return static_cast<int32_t>(::SendMessageW(
      owner, kCopy, 0, reinterpret_cast<LPARAM>(&request)));
}
