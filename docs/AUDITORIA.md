# Auditoría técnica de DockToggle

Fecha: 14 de diciembre de 2026 · macOS 27.2.1 (Apple Silicon) · una pantalla, Dock abajo, sin ampliación, «Minimizar en el ícono de la app» activado.

Todo lo que aparece como «probado» se ejecutó en este Mac, con clics reales en el Dock (control de pantalla) o con las pruebas automatizadas sobre ventanas reales. Lo que no se pudo probar figura en «Pendiente».

## 1. Estado inicial

- La app cierra y abre la app del frente al hacer clic en su ícono del Dock. Intercepta los clics con un *event tap*, minimiza la ventana del frente, aparta las de atrás, oculta la app y luego restaura en orden.
- 742 líneas en 10 archivos, sin pruebas automatizadas.
- Instalada en `/Applications`, firmada *ad hoc*, con el permiso de Accesibilidad concedido y en modo Minimizar.

## 2. Problemas encontrados

| # | Problema | Cómo reproducirlo | Gravedad |
|---|---|---|---|
| P1 | Tras reiniciar DockToggle (actualizarla, reiniciar el Mac, que se cierre), una app «cerrada» con varias ventanas vuelve **sin su ventana principal**: esta queda minimizada. | Finder con 2 ventanas del mismo tamaño → clic en su ícono (se cierra) → reiniciar DockToggle → clic en su ícono. | Alta: además, cada `install.sh` reinicia la app. |
| P2 | Si se cierra dos veces sin abrir entremedio, una ventana **queda minimizada para siempre**. | Cerrar Finder → reactivarlo con Cmd-Tab → clic (cierra otra vez) → clic (abre): vuelve solo una. | Media |
| P3 | Si DockToggle se cierra a mitad de una animación, las ventanas apartadas **se quedan en la esquina**. `install.sh` la cierra con `pkill`, que no pasa por `applicationWillTerminate`. | Lectura del código; reproducido en la prueba de integración 7. | Media (ventana de ~0,6 s) |
| P4 | En pantalla completa, intenta minimizar (macOS lo rechaza en silencio), espera 0,5 s y la app no queda marcada como oculta. | Notas a pantalla completa → lógica de cierre. | Baja |
| P5 | Si se pierde el «soltar» de un clic, el siguiente clic le reenvía al Dock un clic viejo. | Lectura del código. | Baja |
| P6 | Sin pruebas automatizadas; la lógica mezclada con Accesibilidad no se podía probar. | — | Mantenimiento |

Problemas de rondas anteriores, ya corregidos antes de esta auditoría y revalidados aquí: Xcode (ventana que no se puede minimizar), apps de iPad (JWLibrary) y ventanas de atrás que saltaban a la esquina.

## 3. Causas raíz

- **P1:** el registro de qué ventana se minimizó vivía solo en memoria (`[pid: AXUIElement]`). Los elementos de Accesibilidad no se pueden guardar entre procesos, así que al reiniciar se perdía. Sin registro, el clic pasaba al Dock, que solo muestra la app.
- **P2:** el registro guardaba **una** ventana por app; el segundo cierre sobrescribía el primero.
- **P3:** solo existía la limpieza al final de la animación; nada se ocupaba de una salida a medias, y SIGTERM terminaba el proceso sin avisar.
- **P4:** `kAXMinimized` aparece como modificable aunque la ventana esté a pantalla completa; no se miraba `AXFullScreen`.
- **P5:** al llegar un clic nuevo con otro pendiente, se llamaba a `giveBack()`, que reenvía el clic pendiente.

## 4. Archivos y componentes modificados

| Archivo | Cambio |
|---|---|
| `Sources/WindowChoreographer.swift` | Reescrito: lista de ventanas cerradas por app, recuperación tras reinicio, registro de ventanas apartadas, pantalla completa. |
| `Sources/WindowFingerprint.swift` | **Nuevo.** Huella de ventana (marco + título), emparejamiento y almacenamiento en las preferencias. |
| `Sources/ClickDecision.swift` | **Nuevo.** Decisión de cada clic como función pura. |
| `Sources/DockGeometry.swift` | **Nuevo.** Zona del Dock, esquina para apartar ventanas y ventana tapada, como funciones puras. |
| `Sources/DockToggler.swift` | Usa `ClickDecision`; nuevo `stop()`. |
| `Sources/Accessibility.swift` | `windows(of:)`, `isFullScreen`, `fingerprint(of:)`; la geometría pasa a `DockGeometry`. |
| `Sources/DockClickTap.swift` | Descarta clics pendientes viejos en vez de reenviarlos; registro más limpio. |
| `Sources/AppDelegate.swift` | `applicationWillTerminate` y manejo de SIGTERM: devuelve las ventanas apartadas. |
| `Tests/` | **Nuevo.** Pruebas unitarias (31) y de integración (35 comprobaciones, 7 escenarios). |
| `README.md` | Pruebas y comportamiento. |

## 5. Soluciones implementadas

- **P1:** al cerrar se guarda la huella de cada ventana minimizada (marco y título) por app. Si DockToggle no tiene registro en memoria, busca entre las ventanas minimizadas las que coinciden: primero por marco (±2 pt) y, si hay empate, por título. La huella se borra al abrir o cuando la app se cierra.
- **P2:** el registro es una lista. Al abrir se restauran todas, de la más antigua a la más reciente, para que la más reciente quede delante.
- **P3:** las ventanas apartadas se registran mientras dura la animación. `applicationWillTerminate` y un manejador de SIGTERM las devuelven a su sitio.
- **P4:** si la ventana del frente está a pantalla completa, se oculta la app de inmediato.
- **P5:** el clic pendiente viejo se descarta.
- **P6:** la lógica sin efectos se separó en `ClickDecision`, `DockGeometry` y `WindowFingerprint`, y se agregaron `Tests/run.sh` (unitarias) y `Tests/Integration/run.sh` (ventanas reales).

Se mantuvo la arquitectura: el mismo `build.sh`, sin dependencias nuevas y sin SwiftPM ni Xcode.

## 6. Aplicaciones usadas en las pruebas

Finder (1 ventana, 2 tapadas y 2 desplazadas), Notion, Notion Calendar, Terminal, Visual Studio Code, Xcode (ventana de bienvenida que no se puede minimizar), Figma, JWLibrary (app de iPad), Notas (sin ventanas y a pantalla completa), Calculadora (ventana de tamaño fijo), Editor de Texto, y una app de prueba propia de dos ventanas para las pruebas de integración.

No se pudieron controlar: **Google Chrome** (solo lectura para el control de pantalla), **Spotify** (bloqueada por política) y Safari.

## 7. Resultados

### Antes de corregir (clics reales)

| Caso | Resultado |
|---|---|
| Finder (tapadas y desplazadas), Notion, Notion Calendar, Terminal, VS Code, Figma, JWLibrary, Xcode, Calculadora, Editor de Texto | ✅ Cierra y abre |
| Notas sin ventanas: el Dock la vuelve a abrir | ✅ |
| Modo Ocultar | ✅ |
| Doble clic rápido: el segundo se ignora | ✅ |
| **P1:** reinicio de DockToggle con Finder cerrado | ❌ La ventana del frente queda minimizada |
| **P2:** dos cierres seguidos | ❌ Una ventana queda minimizada |
| **P4:** pantalla completa | ⚠️ Sale de la pantalla completa, con 0,5 s de demora y la app sin ocultar |
| Pruebas de integración (primera versión) | 29/35; las 6 fallas eran de la propia prueba y se corrigieron en ella |

### Después de corregir

| Caso | Resultado |
|---|---|
| **P1** con clics reales: cerrar Finder → reiniciar DockToggle → abrir | ✅ «recuperadas 1 de 1», las dos ventanas vuelven |
| **P2** con clics reales: cerrar → Cmd-Tab → cerrar → abrir | ✅ Vuelven las dos |
| **P3:** `kill -TERM` termina con código 0 y pasa por la limpieza | ✅ (y prueba de integración 7) |
| **P4:** Notas a pantalla completa, con el código final | ✅ Se oculta de inmediato |
| Notion, Notion Calendar, Terminal, Xcode, VS Code, Figma, JWLibrary, Notas, Calculadora, Editor de Texto, con clics reales | ✅ Todas cierran y abren |
| Pulsación larga sobre la app activa | ✅ Abre el menú del Dock y la app sigue abierta |
| Pruebas unitarias | ✅ 31/31 |
| Pruebas de integración | ✅ 35/35 |
| Funciona después de reiniciar DockToggle | ✅ (copia de desarrollo reiniciada) |

## 8. Pendiente

- **Instalar la versión corregida.** Tu copia de `/Applications` sigue siendo la anterior: hay que ejecutar `./install.sh` y volver a dar el permiso de Accesibilidad. No pude validar la copia instalada después de eso, porque el permiso solo lo puedes dar tú.
- **Chrome, Spotify y Safari** no se pudieron probar con clics reales. Chrome lo validaste tú en la ronda anterior, y Spotify tiene una sola ventana normal, como las apps que sí funcionan.
- **Clic en el Dock a pantalla completa:** con clics simulados, el Dock no aparece en pantalla completa. Se probó la misma lógica llamándola directamente, no el clic.
- **No probado por falta de hardware o de configuración:** varias pantallas, el Dock a la izquierda o a la derecha, ocultación automática y ampliación. La lógica está cubierta por pruebas unitarias. No cambié la posición de tu Dock para no tocar tu configuración.
- **Límite de macOS:** al cerrar con varias ventanas tapadas, asoma una esquina de unos 40 × 107 pt de la ventana apartada durante unos 0,3 s. macOS no deja sacar una ventana del todo de la pantalla, y las animaciones de minimizar se dibujan por encima de todo, así que no hay una forma pública de ocultar una sola ventana.
- **Límite de macOS:** una ventana en otro escritorio (Space) no aparece en Accesibilidad hasta que vas a él; esas ventanas se ocultan y se muestran con la app.
- **Nota vacía en Notas:** durante la prueba de pantalla completa, un clic cayó dentro de Notas y creó una nota vacía («Nueva nota», en «En mi Mac»). No la borré; puedes eliminarla tú.

## 9. Recomendaciones

1. **Firma estable.** Con firma *ad hoc*, cada instalación cambia la identidad de la app, macOS olvida el permiso e `install.sh` tiene que borrarlo. Un certificado propio de firma de código (gratuito, solo para este Mac) o uno de Apple Development mantendría el permiso entre versiones. Crearlo requiere tu autorización y tu contraseña.
2. **Control de versiones.** El proyecto no está en git; conviene iniciarlo para poder volver atrás.
3. **Probar antes de instalar:** `Tests/run.sh` (sin permisos, segundos) y `Tests/Integration/run.sh` (con permiso de Accesibilidad para la Terminal, unos 40 s).
4. **Diagnóstico:** abrir la app con `open -a /Applications/DockToggle.app --env DOCKTOGGLE_DEBUG=1 --stderr /tmp/docktoggle.log` registra cada decisión («clic en X → close/restore/pass») y cada paso de la animación. Ver el README.

## Anexo: parpadeo al abrir Chrome (14 de diciembre, 22:50)

**Síntoma:** al volver a abrir Chrome con dos perfiles, el otro perfil aparecía un instante delante del que se estaba restaurando.

**Medición** (orden de las ventanas de Chrome leído cada 4 ms en el servidor de ventanas, con clics reales):

- La ventana restaurada (`A`) terminaba de salir del Dock, pero DockToggle tardaba 0,37 s en enterarse: esperaba a que Chrome respondiera por Accesibilidad, y Chrome no responde mientras repinta.
- Al mostrar la app, **`B` quedaba delante de `A` durante 17 ms** (un fotograma) hasta que DockToggle volvía a subir `A`.

**Causa raíz:** al cerrar, cuando `A` se minimiza, Chrome convierte a `B` en su ventana principal. Al activarse, Chrome pone delante su ventana principal (`B`), y DockToggle corregía el orden **después**. Las esperas fijas de 0,05 s y 0,15 s del código solo disimulaban el problema.

**Corrección:**

- `Sources/WindowServer.swift` (nuevo): lee en el servidor de ventanas qué está en pantalla, con su número y su marco, sin preguntarle a la app.
- `WindowChoreographer`: al cerrar guarda el número de ventana de `A`. Al abrir detecta el final de la animación por el marco real de `A`, la convierte en ventana principal **antes** de activar la app y solo vuelve a subirla si el orden real sale mal (y lo registra). Se quitaron las dos esperas fijas.
- `AppDelegate`: solo puede haber una copia de DockToggle; dos copias interceptaban los mismos clics. `DOCKTOGGLE_ALLOW_SECOND=1` permite una segunda solo para probar versiones nuevas.

**Resultado en Chrome real:** el orden es `A > B` en todo momento; no hubo ningún fotograma con `B` delante ni hizo falta reordenar. Quedan unos 0,32 s entre el final de la animación y la activación: es el tiempo que Chrome tarda en volver a responder tras restaurar su ventana. La ventana ya está completa y en su sitio; solo la barra de título pasa de inactiva a activa.

**Sin regresiones:** pruebas unitarias 31/31, integración 35/35, y clics reales en Finder (3 ventanas), Notion y Terminal.

## Anexo 2: parpadeo al terminar de abrir Chrome (14 de diciembre, 23:00)

**Prueba A/B con el usuario**, mientras se registraba cada 4 ms el estado de las ventanas de Chrome:

- **A, con DockToggle:** el usuario ve un parpadeo **al terminar de abrir**. A nivel de ventanas todo está limpio: la ventana restaurada sale sola, queda delante y el otro perfil nunca se pone encima.
- **B, con DockToggle en pausa** (minimizar con el botón amarillo o ⌘M y restaurar desde el Dock, solo macOS y Chrome): **el usuario ve el mismo parpadeo.** Las ventanas se comportan igual que en A.

**Conclusión:** el parpadeo no viene de DockToggle. Es Chrome volviendo a pintar el contenido de una ventana que estuvo minimizada: mientras está fuera de la vista deja de pintar su contenido, y al volver lo repinta. Pasa igual sin DockToggle, así que no hay nada que corregir en su código. No se cambió el código en esta ronda.

**Pruebas adicionales con el usuario:**

- Ocultar en vez de Minimizar: **el parpadeo desaparece.**
- Ventanas de los dos perfiles de distinto tamaño, para que una no tape del todo a la otra: sigue igual.
- Chrome abierto con `--disable-backgrounding-occluded-windows`: sigue igual.

Con Minimizar, el parpadeo es Chrome repintando una ventana restaurada. Ni DockToggle ni las opciones de Chrome probadas lo evitan; la única forma comprobada de no verlo es usar Ocultar.

## Anexo 3: cerrar todas las ventanas (15 de diciembre)

**Pedido:** al cerrar, todas las ventanas de la app deben ir al ícono, no solo la del frente.

**Por qué solo iba una:** no era un fallo al enumerar las ventanas. Era la regla anterior, pedida así: minimizar la del frente y ocultar las demás con la app.

**Cambio:** `WindowChoreographer.close` minimiza todas las ventanas de la app (la del frente primero), espera a que todas estén minimizadas (tiempo máximo proporcional al número de ventanas) y oculta la app si alguna no se pudo minimizar. Al abrir se restauran todas y la del frente queda delante. Se eliminó el código que apartaba ventanas a una esquina (`parkingSpot`, `isCovered`, la limpieza al salir y el manejo de SIGTERM), que ya no hace falta. Con eso desaparece también la esquina de ~40 × 100 pt que asomaba.

**Pruebas:**

- Unitarias 24/24 (se quitaron las de la geometría para apartar ventanas).
- Integración 43/43: 2 ventanas, 3 ventanas, reinicio, distinto tamaño, una ventana, sin minimizar y mixta.
- Con clics reales:
  - Finder con 3 ventanas: 3 de 3 al ícono y vuelven las 3.
  - Chrome con 2 ventanas: cerrado por el usuario y abierto por Claude, las 2 vuelven.
  - Chrome con 3 ventanas: validado por el usuario y en el registro.
- En una apertura de Chrome, el registro mostró que Chrome puso otra ventana delante al activarse y DockToggle la volvió a subir; en la de 3 ventanas no pasó.
