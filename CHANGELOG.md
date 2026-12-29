# Changelog

## 2.6.1 (Godot 3D, rama godot-3d) - 2026-12-29

- **Camara mas alejada en eventos y regalos**: la distancia se adapta a la forma de la pantalla, para que en moviles alargados no se corte nada.
- Al recibir un regalo, los demas animales se apartan para no tapar al premiado.

## 2.6.0 (Godot 3D, rama godot-3d) - 2026-12-29

- **Graficos avanzados con Vulkan** (renderizador «Mobile» de Godot): luz mas suave, resplandor en bombillas y fuegos, cielos sin franjas y fondo desenfocado en los planos de camara. Necesita instalar el APK 2.6.0 una vez; si el movil no tiene Vulkan, la app usa OpenGL sola.
- **Calidad de imagen a elegir**: Automatica, Baja, Media, Alta y Ultra. Se abre manteniendo pulsado el engranaje y se recuerda. Automatica baja de nivel sola si el juego va lento.
- El contenido es el mismo para los dos modos: el APK anterior tambien recibe el selector por actualizacion automatica.
- Sombras de contacto, nieve, barro y luces calibrados para que los colores sean iguales en los dos modos.

## 2.5.0 (Godot 3D, rama godot-3d) - 2026-12-29

- **Eventos en la granja**: cada minuto mas o menos pasa algo especial y la camara va a verlo: un ovni simpatico, un globo que reparte merienda, un huevo gigante con un dinosaurio, un desfile de pinguinos, una bola gigante, fuegos artificiales y (en Navidad) Papa Noel con sus renos. Deslizar el dedo devuelve la camara al nino.
- **Regalos**: la camara va al animal que recibe el regalo y lo rodea mientras lo celebra.
- **Banera con ducha y espuma** para lavar a los animales llenos de barro. Van solos, se les puede llevar con el dedo o tocar la banera para llamarlos. El barro ya casi no se quita solo.
- **Sombras nitidas**: mapa de sombras de 4096, dos tramos y bordes suaves. Si el movil va justo, bajan de resolucion solas.
- Arreglado: un animal cogido mientras iba montado en otro no hacia caso al tobogan ni al carrito al soltarlo.

## 2.4.0 (Godot 3D, rama godot-3d) - 2026-12-29

- **Tema de Navidad** (del 1 de diciembre al 8 de enero, se pone y se quita solo): nieve, abeto gigante con luces y regalos, muñeco de nieve, guirnaldas en casas y valla, coronas, bastones de caramelo, trineo, gorros y cuernos de reno, galletas de jengibre y estanque convertido en pista de patinaje. El boton de lluvia hace nevar y deja un muñequito.
- Villancicos de dominio publico con arreglo propio: «Jingle Bells» y «Deck the Halls» de dia, «Noche de paz» de noche.
- **Oclusion ambiental**: calculada en cada modelo al esculpirlo y sombras de contacto en el suelo bajo casas, juguetes, animales y pelotas. No cuesta rendimiento en el movil.
- **Mejor iluminacion**: luz de cielo y rebote del suelo en todos los materiales.
- **Corral el doble de grande** (35 x 45).
- **Pantalla de inicio** con la mascota y el numero de version mientras se construye la granja.
- El paisaje se reparte en parcelas: solo se dibuja lo que se ve.

## 2.3.0 (Godot 3D, rama godot-3d) - 2026-12-29

- **Actualizacion automatica**: la app mira sola si hay version nueva, descarga el contenido (unos 9 MB) y lo estrena la proxima vez que se abre, sin instalar nada. Las actualizaciones van firmadas; si una sale defectuosa, la app la descarta y vuelve a la version del APK.
- Boton verde (mantener pulsado, para mayores) cuando hay una version nueva lista.
- La app pide permiso de internet solo para esto. No envia ningun dato.

## 2.2.0 (Godot 3D, rama godot-3d) - 2026-12-22

- **Camara libre**: deslizar un dedo recorre toda la granja (el suelo sigue al dedo, con inercia); dos dedos acercan, alejan y giran. Se queda donde se deja. El boton de la casita alterna entre ver toda la granja y volver al centro.
- Al arrastrar un animal hacia el borde, la camara avanza sola para llevarlo adonde sea.
- **Corral 2,4 veces mas grande** (24 x 32), ahora con pradera, plaza de arena y un camino hasta cada casa. Estanque y charco mas amplios.
- Los animales se ven mucho mas grandes en pantalla.
- La comida, las burbujas, las pelotas y los regalos aparecen donde mira la camara.
- Al tocar una casa o el tobogan, los animales vienen corriendo.
- Deslizar ya no planta flores: se plantan con un toque.

## 2.1.0 (Godot 3D, rama godot-3d) - 2026-12-22

- **Una casa para cada especie**, con diseño propio: cerditos, vaca (tejado a manchas), gallina y pollitos, oveja (tejado de lana), caballo (estrellas), pato (junto al estanque), conejo (madriguera) y perrito (hueso).
- De noche cada animal entra por su puerta y duerme dentro; el tejado se abre para verlo y las casas brillan.
- Tocar una casa hace que sus dueños entren corriendo y saluden. De día también la visitan por su cuenta.
- **Corral un 57 % mas grande** (14,4 x 22,4), con todo recolocado y mas sitio libre en el centro.
- Animales un poco mas grandes en pantalla. El pato ya no se queda atascado al salir del agua.

## 2.0.0 (Godot 3D, rama godot-3d) - 2026-12-22

Rehecho entero, pensado para niños de 2 años: todo responde al instante, no se puede fallar, no hay que leer y se puede jugar con varios dedos.

- **Animales nuevos esculpidos** en un mismo estilo de juguete (una malla suave con esqueleto, sin modelos de terceros): cerdita, 3 cerditos, oveja, vaca, caballo, gallina, 3 pollitos, pato, conejo y perrito. Con parpadeo, boca, orejas y cola de muelle y cuerpo que se estira y aplasta.
- **Arrastrar animales**: cuelgan del dedo. Al soltarlos rebotan en la cama elástica, nadan en el estanque, se embarran, bajan por el tobogán, montan a caballito o pasean en el carrito del tractor.
- **Entre animales**: besitos, pilla-pilla, a caballito, desfile, corro, charlas, tobogán por turnos y fútbol.
- **Tocar**: saludo, voltereta y cosquillas según los toques seguidos; aparece el nombre del animal. El árbol da manzanas, el granero hace «cucú», la paja esconde un pollito, el tractor arranca, y el suelo planta flores que suenan como un xilófono.
- **Botones**: comida, burbujas que se explotan, pelotas, baile a compás, lluvia con arcoíris, día/noche.
- **Regalos** en globo cada 14 estrellas, con sombreros que se quedan guardados.
- **Física real** para pelotas y comida; muelles en animales, cama elástica, paja y botones.
- **Música propia** de día y nana de noche, y efectos nuevos suaves.
- **Interfaz** sin texto: botones de gelatina con iconos 3D, anillo de estrellas, portada animada; vertical y horizontal.
- La resolución 3D se ajusta sola en móviles modestos. Silencio: mantener pulsado el altavoz. Salir: «atrás» dos veces.
- Se retiran los modelos de Quaternius (ya no hacen falta).

## 1.3.1 (Godot 3D, rama godot-3d) - 2026-12-09

- **Interfaz pulida** (ui.gd): entrada suave con fundido+rebote (tarjeta, botones, burbuja, dock)
- **Pancita mejorada**: transición suave, color según hambre (verde/ámbar/rojo), carita que "pop" al cambiar
- **Estrellas**: confeti al ganarlas
- **Tema nocturno**: aplicado a tarjeta, burbuja y título
- **Animal seguido**: etiqueta con nombre y animación de entrada
- **Globos y botones**: balanceo suave desfasado
- **Tooltips**: en botones y globos
- **Gráficos**: nubes que cambian de color, hierba alrededor
- **Animales**: ovejas caminando, pollitos sin atascarse, pelota controlada

## 1.3.0 (Godot 3D, rama godot-3d) - 2026-12-09

- **Corral mas grande** (16 x 12): casita, tobogan, nido, barro y bebedero recolocados con mas espacio.
- **Camara que sigue al animal tocado** (etiqueta con su nombre y boton ✕); a los 12 s sin tocar nada vuelve sola a la vista del corral. Boton 🏡 para volver al momento. El zoom con pellizco se recuerda.
- **Interfaz nueva**: fuente redondeada Fredoka, tarjeta de la granja con avatar, estrellas que rebotan y pancita con carita, burbuja de mensajes animada, barra inferior con botones redondos y su nombre, globos con cuerda que flotan y explotan con confeti, botones ☀️/🌙 y 🏡.
- **Graficos**: colinas al fondo, nubes que se mueven (y cambian de color con el dia), miles de briznas de hierba.
- **Animaciones**: los cerditos se estiran al saltar y se aplastan un poco al caer.
- **Arreglos**: las ovejas apoyan las patas en el suelo (se ajusta con los huesos de los pies); pollitos, ovejas y cerditos dejan de empujar contra obstaculos si no avanzan; la pelota ya no sale volando ni se queda en las esquinas (rueda suave hacia dentro cerca de la valla y tiene velocidad maxima).

## 1.2.1 (Godot 3D, rama godot-3d) - 2026-12-09

- Primera version firmada con la **clave fija** del proyecto (secretos del repo): a partir de aqui cada version nueva se instala encima de la anterior sin desinstalar. Mismo contenido que la 1.2.0.

## 1.2.0 (Godot 3D, rama godot-3d) - 2026-12-08

- **Día y noche**: ciclo de 4 minutos con amanecer y atardecer anaranjados, luna, estrellas, luciérnagas y farolillo en la casita. Botón ☀️/🌙 para cambiar al momento.
- **La casita tiene puerta**: los cerditos entran y salen por ella (rutas por la puerta), la visitan de día y de noche duermen dentro cada uno en su sitio; el tejado se vuelve transparente para verlos. Por la mañana salen.
- **Tobogán**: escalera, plataforma y rampa; lo usan la mamá, los bebés, las ovejitas y los pollitos («¡Uiii!»).
- **Más animales**: 2 ovejitas dentro del corral y vaca y caballo en el prado (modelos 3D animados CC0 de Quaternius), 4 pollitos que corretean, picotean, siguen al líder y duermen en su nido. Sonidos CC0 de animales bebé.
- **Más animaciones**: mimitos de los bebés con mamá, visitas a la casita, inclinación al subir y bajar el tobogán, sacudidas, siestas y despertares.
- **Pelota arreglada**: el bebedero y la casita van pegados a la valla (ya no queda hueco detrás) y si la pelota se queda atascada rueda sola hacia el centro.
- Créditos de recursos libres en `godot/CREDITS.md`.

## 1.1.0 (Godot 3D, rama godot-3d) - 2026-12-08

- Corral mucho mas grande (12 x 9), con casita de madera con paja dentro, charco de barro mas grande y bebedero nuevo.
- Tres cerditos bebe juguetones (rosa, rosa claro y con manchitas): siguen a mamá, juegan a pillarse, empujan la pelota, se revuelcan en el barro y se echan la siesta junto a mamá. Voz mas aguda.
- Pelota de colores que rueda y rebota cuando la empujan.
- Animaciones nuevas: revolcarse en el barro pataleando, sacudirse el barro, dormir con «Zzz», sentarse, bailar a saltitos, olisquear el suelo, comer moviendo la cabeza y ponerse panza arriba al tocarla.
- Al tocar el suelo, mamá va y los bebés la siguen; globos y vueltas hacen bailar a toda la familia.
- CI preparado para firma fija del proyecto (export release con secretos del repo): con ella las actualizaciones se instalan encima sin desinstalar.

## 1.0.0 (Godot 3D, rama godot-3d) - 2026-12-08

- Nueva version 3D en `godot/` con Godot 4.7.2: corral con luces y sombras reales, cerdita 3D animada, comida 3D, corazones 3D, granero, arboles y mariposa.
- Camara orbital con arrastre y zoom con pellizco; sonido posicional 3D.
- Icono nuevo renderizado de la cerdita 3D.
- Workflow `Godot Android` que exporta el APK en GitHub Actions (gratis en repo publico).

## 0.4.0 - 2026-12-08

- Pantalla completa inmersiva: el corral ocupa toda la pantalla; estrellas, pancita y mensajes arriba y globos + botones redondos grandes (manzana, zanahoria, maiz, vueltas) flotando abajo. Respeta la muesca de la camara.
- La camara se encaja sola al tamaño de pantalla; en vertical el corral se pone a lo largo.
- Sonidos rehechos en estilo tierno de cerdito bebe (agudos, cortos y suaves): los anteriores eran graves y asperos y daban miedo.

## 0.3.0 - 2026-12-08

- Nueva vista: corral en 3D desde arriba (`CorralView`, perspectiva y orden de profundidad propios con `Canvas`), con camara que se gira arrastrando.
- La cerdita camina por el corral con patas, orejas, rabito en espiral, parpadeo y sombra; pasea sola, se mancha en el charco de barro y se lava en el bebedero.
- Tocar el suelo la lleva hasta ahi; la comida cae dentro del corral y la cerdita va a comersela.
- Sonidos rehechos por sintesis fuente-filtro: 3 oinks, resoplido, chillido, alegria, bocados, chapoteo, sorbos y globo; con paneo estereo segun donde este la cerdita.
- La pancita se vacia poco a poco y avisa cuando tiene hambre.
- Se quitan los dibujos planos antiguos (`pig_vector`, `pig_bow`).

## 0.2.1 - 2026-12-07

- Correccion de compilacion: el margen inferior del emoji de comida en vuelo era Float y la API espera Int (`.toInt()`).

## 0.2.0 - 2026-12-07

- Rediseño como juego interactivo para una niña de 2 años: botones enormes siempre visibles, sin menus desplegables.
- Animacion continua de la cerdita (balanceo) y de los globos.
- Particulas de corazones/estrellas y comida que vuela hacia la cerdita al tocarla/alimentarla.
- Globos de colores que explotan con sonido «PUM» sintetizado; al explotar el primero, la cerdita se pone un lazo.
- Boton para dar vueltas (giro de 360 grados con chillido) y contador de estrellas en pantalla.

## 0.1.0 - 2026-12-07

- Primera version: app nativa minima «Cerdito Jugueton».
- Cerdito vectorial tocable: al pulsarlo salta, dice una frase y suena un oink sintetizado.
- Opciones para alimentar al cerdito: manzana, zanahoria y maiz, con barra de tripa, sonido de bocados y contador de comidas.
- Boton de jugar con balanceo y chillido alegre.
- Compilacion en GitHub Actions (`ubuntu-latest`, tope 20 min) con artefactos APK debug + AAB sin firmar durante 7 dias.
