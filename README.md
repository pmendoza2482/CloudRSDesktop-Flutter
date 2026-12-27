# CloudRS Desktop

Monorepo Flutter (Windows) del ecosistema CloudRS.

| Carpeta | Contenido |
|---|---|
| `packages/cloudrs_core` | Núcleo compartido: API, sesión, login, tema ERP, permisos/seguridad, diálogos, ventana |
| `apps/pos` | CloudRS POS (`cloudrs_pos.exe`) |
| `apps/admin` | CloudRS Administrador (`cloudrs_admin.exe`) |
| `docs` | Notas de migración (`MIGRACION_POS.md`, `MIGRACION_ADMIN.md`) |

```
flutter pub get                       # en la raíz
cd apps/pos   && flutter test && flutter build windows --release
cd apps/admin && flutter test && flutter build windows --release
```
