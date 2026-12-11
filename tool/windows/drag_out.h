#ifndef RUNNER_DRAG_OUT_H_
#define RUNNER_DRAG_OUT_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// Canal "mgd/arrastrar": arrastra archivos/carpetas ya descargados desde la app
// hacia el Explorador de Windows (u otra app que acepte archivos).
// Lo copia tool/patch_platforms.py windows a windows/runner/.
void RegisterDragOut(flutter::BinaryMessenger* messenger, HWND window, HWND view);

#endif  // RUNNER_DRAG_OUT_H_
