# GPT Doctor

Utilidad local para Windows 10 pensada para cuando la PC se vuelve pesada por procesos residuales de agentes/dev, Chrome/Edge, Explorer, WSL o I/O intermitente.

## Archivos

- `GPT Doctor.bat`: abre un menu interactivo.
- `GPT Doctor - Alivio rapido.bat`: ejecuta directamente el alivio rapido.
- `GPT_Doctor.ps1`: script principal.

## Que hace el alivio rapido

- Guarda snapshot de procesos antes/despues.
- Cierra `node.exe` y `git.exe` si quedaron vivos.
- Cierra `msedge.exe` si esta en segundo plano.
- Intenta detener `WSLService` solo en la sesion actual.
- Reinicia `explorer.exe`.
- Guarda reportes en `Desktop\GPT_Doctor_Reports`.

## Que NO hace

- No borra archivos.
- No limpia carpetas.
- No toca repos.
- No desactiva Windows Defender.
- No cambia configuraciones permanentes de servicios.
- No requiere Git Bash ni WSL.
- No instala dependencias.

## Uso recomendado

1. Guardar la carpeta `GPT Doctor` en el Escritorio.
2. Cuando la PC se ponga pesada, hacer doble click en `GPT Doctor.bat`.
3. Elegir `1) Alivio rapido recomendado`.
4. Si vuelve el problema, elegir `2) Solo diagnostico` y compartir la carpeta de reportes.

## Nota

Si queres que WSLService quede en modo manual permanente, hay que ejecutar PowerShell como administrador y hacerlo aparte. Este script no lo cambia automáticamente.
