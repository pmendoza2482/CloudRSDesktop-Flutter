import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/auth/auth_repository.dart';
import 'package:cloudrs_core/config/app_config.dart';
import 'package:cloudrs_core/config/config_store.dart';
import 'package:cloudrs_core/network/api_client.dart';

final configStoreProvider = Provider<ConfigStore>((_) => ConfigStore());

/// Configuración de instalación (URL del backend + número de caja de esta PC).
class AppConfigNotifier extends AsyncNotifier<AppConfig> {
  @override
  Future<AppConfig> build() => ref.read(configStoreProvider).cargar();

  Future<void> guardar(AppConfig config) async {
    await ref.read(configStoreProvider).guardar(config);
    state = AsyncData(config);
  }
}

final appConfigProvider = AsyncNotifierProvider<AppConfigNotifier, AppConfig>(
  AppConfigNotifier.new,
);

/// Repositorio de auth (sesión en memoria). Se recrea si cambia la configuración.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final config = ref.watch(appConfigProvider).requireValue;
  return AuthRepository(ApiClient.crearBasico(config));
});

/// Dio autenticado contra la API configurada.
final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider).requireValue;
  final auth = ref.watch(authRepositoryProvider);
  return ApiClient.crear(config, auth).dio;
});
