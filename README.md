<p align="center">
  <img src="docs/icon.png" width="128" alt="Ícono de DockToggle">
</p>

<h1 align="center">DockToggle</h1>

<p align="center">
  <strong>Haz clic en el ícono del Dock de la app que estás usando y desaparece. Otro clic y vuelve.</strong><br>
  Lo que macOS nunca trajo de serie, en una app pequeña que trabaja en segundo plano.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14 o posterior">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/Apple%20Silicon-nativo-34C759" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/dependencias-0-blue" alt="Sin dependencias">
</p>

---

## ✨ Qué hace

En Windows, hacer clic en el ícono de la app activa la minimiza. En macOS no pasa nada. **DockToggle lo arregla:**

| Clic en el ícono del Dock… | Resultado |
|---|---|
| de la app que tienes **al frente** | Se cierra: su ventana se va al ícono |
| de una app que **cerraste con DockToggle** | Vuelve tal como estaba |
| de cualquier otra app | Lo de siempre: el Dock la abre o la trae |

### Pensada para varias ventanas

Si tienes **varias ventanas** de la misma app, por ejemplo dos perfiles de Chrome:

- Solo la ventana que estás usando hace la animación hacia el ícono. Las demás se apartan sin que se vean.
- Al volver, sale primero tu ventana y las demás aparecen **detrás**, ya tapadas.
- Ninguna queda minimizada, así que puedes seguir alternando entre ellas con **⌘`** (o tu atajo).

### Detalles que se notan

- 🖱️ **Mantener presionado** o **arrastrar** el ícono funciona como siempre: aparece el menú del Dock.
- ⌨️ **⌘, ⌥, ⌃ y ⇧ + clic** llegan intactos al Dock.
- 🔄 **Sobrevive a reinicios:** si cierras una app y luego reinicias DockToggle o el Mac, la reconoce y la restaura bien.
- 🪟 **Casos especiales resueltos:** ventanas que no se pueden minimizar, pantalla completa, apps de iPad y ventanas de distinto tamaño.
- 👻 **Invisible:** no aparece en el Dock. Se maneja desde la barra de menú o abriéndola desde Spotlight.
- 🚫 **Lista de exclusión** por app, y modo **Ocultar** como alternativa a minimizar.

## 📦 Instalación

### Compilar desde el código

Necesitas las herramientas de línea de comandos de Xcode (`xcode-select --install`).

```bash
git clone https://github.com/codewithsebas/DockToogle.git
cd DockToogle
./install.sh
```

`install.sh` compila la app, la copia a `/Applications` y la abre.

### Dar el permiso

DockToggle necesita **Accesibilidad** para ver los clics en el Dock y mover ventanas. En la ventana que aparece al abrirla, pulsa **Abrir Accesibilidad** y activa el interruptor. Empieza a funcionar en unos segundos, sin reiniciar.

> [!NOTE]
> La app se firma localmente (*ad hoc*), así que al reinstalar una versión nueva macOS olvida el permiso: `install.sh` lo borra y hay que volver a activarlo.

### Compartirla ya compilada

```bash
ditto -c -k --keepParent build/DockToggle.app DockToggle.zip
```

Quien la reciba la mueve a Aplicaciones y, la primera vez, la permite en **Ajustes del Sistema → Privacidad y seguridad → Abrir igualmente**, porque no está notarizada por Apple.

## ⚙️ Ajustes

Abre DockToggle desde Spotlight o desde su ícono en la barra de menú:

| Ajuste | Para qué sirve |
|---|---|
| **Activado** | Pausa DockToggle sin cerrarla |
| **Al hacer clic: Minimizar / Ocultar** | *Minimizar* lleva la ventana al ícono con animación; *Ocultar* la esconde al instante |
| **Excluir apps** (barra de menú) | Apps en las que DockToggle no interviene |
| **Abrir al iniciar sesión** | Arranca sola con el Mac |

> [!TIP]
> Para que las ventanas se vayan **dentro del ícono** de su app y no queden como miniaturas a la derecha del Dock, activa **Ajustes del Sistema → Escritorio y Dock → Minimizar ventanas en el ícono de la app**.

## 🧠 Cómo funciona

```mermaid
flowchart LR
    A[Clic en el Dock] --> B{DockClickTap<br/>¿es una app abierta?}
    B -- no --> Z[El Dock hace lo de siempre]
    B -- sí --> C{ClickDecision}
    C -- al frente --> D[Cerrar]
    C -- la cerró DockToggle --> E[Abrir]
    C -- otro caso --> Z
    D --> F[WindowChoreographer]
    E --> F
```

- **`DockClickTap`** intercepta los clics del Dock con un *event tap* en su propio hilo, para que una app lenta nunca frene el mouse. Solo retiene los clics que va a manejar.
- **`ClickDecision`** decide qué hacer con cada clic. Es lógica pura, sin efectos, y tiene pruebas.
- **`WindowChoreographer`** ordena las animaciones: aparta las ventanas tapadas, minimiza la del frente y oculta la app. Al abrir, restaura la ventana con la app todavía oculta y la muestra cuando termina la animación.
- **`WindowServer`** lee lo que de verdad está en pantalla sin preguntarle a la app, así que responde aunque la app esté ocupada repintando.
- **`WindowFingerprint`** guarda una huella de cada ventana cerrada (marco y título) para reconocerla tras un reinicio.

<details>
<summary><strong>Estructura del proyecto</strong></summary>

```
Sources/
├── main.swift                arranque en segundo plano
├── AppDelegate.swift         menú, permisos, una sola copia, salida ordenada
├── DockClickTap.swift        intercepta los clics del Dock
├── DockToggler.swift         une el clic con la decisión
├── ClickDecision.swift       qué hacer con cada clic (puro)
├── DockGeometry.swift        zona del Dock y esquina para apartar ventanas (puro)
├── WindowChoreographer.swift orden de las animaciones
├── WindowServer.swift        qué hay realmente en pantalla
├── WindowFingerprint.swift   huellas para sobrevivir a reinicios
├── Accessibility.swift       lectura y control de ventanas
├── StatusWindow.swift        ventana de estado y ajustes (SwiftUI)
├── Preferences.swift         ajustes guardados
├── LoginItem.swift           abrir al iniciar sesión
└── Debug.swift               registro de depuración
Tests/
├── run.sh                    pruebas unitarias
└── Integration/              pruebas con ventanas reales
Icon/make-icon.swift          dibuja el ícono
docs/AUDITORIA.md             auditoría técnica y pruebas realizadas
```

</details>

## 🧪 Pruebas

```bash
Tests/run.sh               # unitarias: lógica pura, sin permisos, en segundos
Tests/Integration/run.sh   # integración: ventanas reales, unos 40 s
```

Las de integración abren una app de prueba con dos ventanas y ejecutan sobre ella la misma lógica que DockToggle usa con el Dock: cerrar y abrir, reinicio, doble cierre, ventanas a la vista, ventanas que no se minimizan y salida a mitad de la animación. Necesitan que la Terminal tenga el permiso de Accesibilidad.

### Depurar

```bash
pkill -x DockToggle; open -a /Applications/DockToggle.app --env DOCKTOGGLE_DEBUG=1 --stderr /tmp/docktoggle.log
tail -f /tmp/docktoggle.log
```

Cada clic deja una línea como `clic en Google Chrome: … → close`, junto con cada paso de la animación.

## ⚠️ Límites conocidos

Son límites de macOS o de las apps, no de DockToggle:

- **Una esquina de ~40 × 100 pt:** al cerrar una app con varias ventanas tapadas, asoma una esquina de la ventana apartada durante unos 0,3 s. macOS no deja sacar una ventana del todo de la pantalla, ni ocultar una sola ventana.
- **Chrome repinta al volver de minimizado:** es un parpadeo de Chrome, que también ocurre sin DockToggle. Con el modo **Ocultar** no aparece.
- **Otros escritorios (Spaces):** las ventanas que están en otro escritorio no aparecen en Accesibilidad hasta que vas a él.

Todo lo probado y sus resultados está en [`docs/AUDITORIA.md`](docs/AUDITORIA.md).

---

<p align="center">Hecho con Swift y AppKit · sin dependencias</p>
