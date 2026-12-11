#include "drag_out.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <ole2.h>
#include <shlobj.h>
#include <shobjidl.h>

#include <memory>
#include <string>
#include <vector>

namespace {

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> g_channel;

std::wstring Widen(const std::string& s) {
  if (s.empty()) return std::wstring();
  int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), &w[0], n);
  return w;
}

// Objeto de datos del Shell con las rutas (como si se arrastraran desde el Explorador).
HRESULT DataObjectFor(const std::vector<std::wstring>& paths, IDataObject** out) {
  std::vector<PIDLIST_ABSOLUTE> pidls;
  HRESULT hr = S_OK;
  for (const auto& p : paths) {
    PIDLIST_ABSOLUTE pidl = nullptr;
    hr = SHParseDisplayName(p.c_str(), nullptr, &pidl, 0, nullptr);
    if (FAILED(hr)) break;
    pidls.push_back(pidl);
  }
  if (SUCCEEDED(hr) && !pidls.empty()) {
    IShellItemArray* items = nullptr;
    std::vector<PCIDLIST_ABSOLUTE> cpidls(pidls.begin(), pidls.end());
    hr = SHCreateShellItemArrayFromIDLists(static_cast<UINT>(cpidls.size()), cpidls.data(),
                                           &items);
    if (SUCCEEDED(hr)) {
      hr = items->BindToHandler(nullptr, BHID_DataObject, IID_PPV_ARGS(out));
      items->Release();
    }
  } else if (SUCCEEDED(hr)) {
    hr = E_INVALIDARG;
  }
  for (auto pidl : pidls) CoTaskMemFree(pidl);
  return hr;
}

}  // namespace

void RegisterDragOut(flutter::BinaryMessenger* messenger, HWND window, HWND view) {
  // DoDragDrop necesita OLE (main.cpp solo inicializa COM).
  OleInitialize(nullptr);
  g_channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "mgd/arrastrar", &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(
      [window, view](const flutter::MethodCall<flutter::EncodableValue>& call,
                     std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() != "arrastrar") {
          result->NotImplemented();
          return;
        }
        std::vector<std::wstring> paths;
        const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
        if (args) {
          auto it = args->find(flutter::EncodableValue("rutas"));
          if (it != args->end()) {
            if (const auto* list = std::get_if<flutter::EncodableList>(&it->second)) {
              for (const auto& v : *list) {
                if (const auto* s = std::get_if<std::string>(&v)) paths.push_back(Widen(*s));
              }
            }
          }
        }
        if (paths.empty()) {
          result->Error("sin_rutas", "No hay nada para arrastrar");
          return;
        }
        IDataObject* data = nullptr;
        HRESULT hr = DataObjectFor(paths, &data);
        if (FAILED(hr) || data == nullptr) {
          result->Error("datos", "No se pudo preparar el arrastre", flutter::EncodableValue(static_cast<int>(hr)));
          return;
        }
        DWORD effect = DROPEFFECT_NONE;
        hr = SHDoDragDrop(window, data, nullptr, DROPEFFECT_COPY, &effect);
        data->Release();
        // Windows se queda con el "soltar" del mouse: se lo avisamos a Flutter para que
        // no quede como si el botón siguiera apretado.
        POINT pt;
        if (GetCursorPos(&pt) && ScreenToClient(view, &pt)) {
          PostMessage(view, WM_LBUTTONUP, 0, MAKELPARAM(pt.x, pt.y));
        }
        result->Success(flutter::EncodableValue(hr == DRAGDROP_S_DROP));
      });
}
