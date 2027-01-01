#include "shareme_threads.h"

#include <windows.h>

#include <tlhelp32.h>

namespace {

DWORD WINAPI Lift(void*) {
  const HANDLE snapshot = ::CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
  if (snapshot == INVALID_HANDLE_VALUE) return 0;
  const DWORD process = ::GetCurrentProcessId();
  THREADENTRY32 entry = {};
  entry.dwSize = sizeof(entry);
  for (BOOL more = ::Thread32First(snapshot, &entry); more;
       more = ::Thread32Next(snapshot, &entry)) {
    if (entry.th32OwnerProcessID != process) continue;
    const HANDLE thread = ::OpenThread(
        THREAD_QUERY_LIMITED_INFORMATION | THREAD_SET_LIMITED_INFORMATION,
        FALSE, entry.th32ThreadID);
    if (thread == nullptr) continue;
    if (::GetThreadPriority(thread) == THREAD_PRIORITY_BELOW_NORMAL) {
      ::SetThreadPriority(thread, THREAD_PRIORITY_NORMAL);
    }
    ::CloseHandle(thread);
  }
  ::CloseHandle(snapshot);
  return 0;
}

}  // namespace

void RunAtFullSpeed() {
  PROCESS_POWER_THROTTLING_STATE state = {};
  state.Version = PROCESS_POWER_THROTTLING_CURRENT_VERSION;
  // Named here and not set below: never for this process. Without this Windows
  // decides by what it sees of the window.
  state.ControlMask = PROCESS_POWER_THROTTLING_EXECUTION_SPEED;
  state.StateMask = 0;
  ::SetProcessInformation(::GetCurrentProcess(), ProcessPowerThrottling, &state,
                          sizeof(state));
}

void LiftPageThread() {
  ::SetThreadPriority(::GetCurrentThread(), THREAD_PRIORITY_ABOVE_NORMAL);
}

void LiftPictureThread() {
  ::QueueUserWorkItem(Lift, nullptr, WT_EXECUTEDEFAULT);
}
