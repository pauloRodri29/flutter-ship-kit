import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'blocker.dart';
import 'urgency_policy.dart';

/// Estado do aparelho. `null` = desconhecido (ex.: desktop sem bateria),
/// e desconhecido nunca bloqueia.
class DeviceStatus {
  final int? batteryPercent;
  final bool? charging;
  final bool? metered;
  final int? freeDiskBytes;

  const DeviceStatus({
    this.batteryPercent,
    this.charging,
    this.metered,
    this.freeDiskBytes,
  });
}

/// Lê o estado do aparelho. A bateria e a rede limitada dependem de plugin
/// Flutter (ex.: `battery_plus`), por isso vêm do app como funções.
class DeviceProbe {
  final Future<int?> Function()? batteryPercent;
  final Future<bool?> Function()? charging;
  final Future<bool?> Function()? metered;
  final int? Function(String path) freeDiskBytes;

  /// Espaço livre lido de forma assíncrona (ex.: pelo canal do Android).
  /// Quando presente, substitui [freeDiskBytes].
  final Future<int?> Function(String path)? freeDiskBytesAsync;

  const DeviceProbe({
    this.batteryPercent,
    this.charging,
    this.metered,
    this.freeDiskBytes = windowsFreeDiskBytes,
    this.freeDiskBytesAsync,
  });

  Future<DeviceStatus> read(Directory dir) async {
    Future<T?> safe<T>(Future<T?> Function()? f) async {
      if (f == null) return null;
      try {
        return await f();
      } on Object {
        return null;
      }
    }

    int? disk;
    try {
      await dir.create(recursive: true);
      final async = freeDiskBytesAsync;
      disk = async != null ? await async(dir.path) : freeDiskBytes(dir.path);
    } on Object {
      disk = null;
    }
    return DeviceStatus(
      batteryPercent: await safe(batteryPercent),
      charging: await safe(charging),
      metered: await safe(metered),
      freeDiskBytes: disk,
    );
  }
}

/// Espaço livre exigido: [diskFactor] × tamanho do instalador (o instalador
/// baixado + os arquivos instalados + folga).
const int diskFactor = 3;

/// Bloqueios para BAIXAR (rede limitada e espaço).
List<UpdateBlocker> downloadBlockers(
    DeviceStatus s, UrgencyPolicy policy, int installerSize) {
  return [
    if (s.metered == true && !policy.allowMeteredDownload)
      const UpdateBlocker(BlockerCodes.meteredConnection),
    if (s.freeDiskBytes != null &&
        s.freeDiskBytes! < installerSize * diskFactor)
      UpdateBlocker(BlockerCodes.lowDiskSpace, data: {
        'required': installerSize * diskFactor,
        'free': s.freeDiskBytes,
      }),
  ];
}

/// Bloqueios para INSTALAR (bateria).
List<UpdateBlocker> installBlockers(DeviceStatus s, UrgencyPolicy policy) {
  final percent = s.batteryPercent;
  return [
    if (percent != null &&
        s.charging != true &&
        percent < policy.minBatteryPercent)
      UpdateBlocker(BlockerCodes.lowBattery, data: {
        'required': policy.minBatteryPercent,
        'current': percent,
      }),
  ];
}

typedef _GetDiskFreeSpaceExC = Int32 Function(
    Pointer<Utf16>, Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>);
typedef _GetDiskFreeSpaceExDart = int Function(
    Pointer<Utf16>, Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>);

/// Bytes livres para o usuário atual no volume de [path] (Windows).
/// `null` fora do Windows ou se a chamada falhar.
int? windowsFreeDiskBytes(String path) {
  if (!Platform.isWindows) return null;
  final fn = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<_GetDiskFreeSpaceExC, _GetDiskFreeSpaceExDart>(
          'GetDiskFreeSpaceExW');
  final dir = path.toNativeUtf16();
  final free = calloc<Uint64>();
  try {
    final ok = fn(dir, free, nullptr, nullptr);
    return ok == 0 ? null : free.value;
  } finally {
    calloc.free(dir);
    calloc.free(free);
  }
}
