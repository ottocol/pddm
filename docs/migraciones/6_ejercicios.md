
# 6.6 Ejercicio de migraciones de datos (0.5 puntos)

Vamos a hacer dos migraciones sobre el modelo de datos de (¡cómo no!) la aplicación de notas: primero una ligera y después otra en la que, además, hay que calcular datos nuevos a partir de los que ya existen.

> Antes de empezar, haz un `commit` con el mensaje `terminada presencial 2`, para poder volver al estado actual del código si lo necesitas.

## Preparar el punto de restauración (0.1 puntos)

- Añade al proyecto el archivo `PuntoRestauracion.swift` y el código del `PersistenceController` de la sección de probar migraciones, cambiando el nombre de la base de datos por el de tu proyecto.
- Añade en el esquema de ejecución los argumentos de lanzamiento `-guardarPunto` y `-restaurarPunto`, ambos desactivados.
- Ejecuta la app (sin argumentos) y asegúrate de tener datos de prueba variados: varias libretas, notas en distintas libretas, alguna nota sin libreta, notas de **varias líneas** y alguna nota con el texto **vacío**. Los necesitarás para comprobar bien las migraciones. Las 10.000 notas que importaste en la sesión de concurrencia ya incluyen notas de varias líneas y algunas vacías; si no las tienes, impórtalas ahora.
- Ejecuta la app una vez con `-guardarPunto` activado y comprueba en la consola que se ha guardado el punto de restauración. Desactiva el argumento.

## Migración ligera (0.15 puntos)

Vamos a hacer dos cambios en el modelo:

- Cambiar el nombre del atributo `texto` de `Nota` por `contenido`.
- Añadir a `Nota` un atributo `favorita` de tipo `Boolean`, no opcional, con valor por defecto `NO`.

Para ello:

1. Crea una nueva versión del modelo, hazla la versión actual y haz en ella los dos cambios. **No pongas todavía el *Renaming ID*.**
2. Actualiza el código para que compile: los errores del compilador te indicarán dónde. No olvides los sitios donde el nombre del atributo aparece en una cadena, como el predicado de la búsqueda, que el compilador no detecta.
3. Ejecuta con `-restaurarPunto` activado. ¿Qué ha pasado con el contenido de las notas?
4. Ahora pon el *Renaming ID* que corresponda y vuelve a ejecutar, también con `-restaurarPunto`. Comprueba que esta vez las notas conservan su contenido, siguen en sus libretas, y que la búsqueda funciona.
5. Cuando todo funcione, desactiva `-restaurarPunto`.

En la entrega, explica en un par de líneas qué ocurrió en el paso 3 y por qué. Comprueba también, abriendo la base de datos como se explica en el apéndice de la primera sesión de Core Data, qué valor tiene la columna de `favorita` en las notas que ya existían.

## Migración con cálculo de datos (0.25 puntos)

Queremos que cada nota tenga un **título**, que será la primera línea de su contenido. Así podremos mostrarlo en la lista en lugar del contenido completo.

> Podríamos pensar en calcular el título con una propiedad calculada en una extensión de `Nota`. Pero recuerda que en los predicados y en la ordenación de las consultas solo se pueden usar atributos del modelo, y queremos poder buscar y ordenar por título en el futuro. Por eso lo guardaremos como un atributo más.

Los requisitos son:

- Añadir a `Nota` un atributo `titulo` de tipo `String`.
- Tras la migración, el título de cada nota existente debe ser la primera línea no vacía de su contenido, sin espacios al principio ni al final. Si el contenido está vacío, el título será "Sin título".
- Las notas nuevas que se creen en la app después de la migración (tanto desde la pantalla de nueva nota como al importarlas) también deben tener su título, calculado con el mismo criterio. Procura no repetir el código que lo calcula: escríbelo una sola vez, por ejemplo como una propiedad en una extensión de `String`, y úsalo en todos los sitios.
- En la lista de notas debe aparecer el título de cada nota.

Esto se podría resolver con una migración manual (un *mapping model* con una *migration policy* que calcule el título), pero en la práctica lo habitual es otra estrategia, más sencilla de escribir y de probar: hacer una **migración ligera** que solo añade el atributo, y después **rellenar los títulos con código normal** al arrancar la app.

Para ello:

1. Como vas a hacer un nuevo cambio en el modelo, **guarda un nuevo punto de restauración** con los datos ya migrados a la versión anterior.
2. Crea una nueva versión del modelo con el atributo `titulo` (opcional) y hazla la versión actual. Al añadir un atributo opcional, Core Data puede hacer la migración ligera sin que tengas que hacer nada más.
3. Escribe una función `rellenarTitulos()` que busque las notas que todavía no tienen título (`titulo == nil`) y les asigne el suyo. Puedes basarte en la función `convertirCategorias()` del apartado "Alternativa: migración ligera + código propio" de los apuntes. Hazla en un **contexto en segundo plano** y **por lotes**, como en la sesión de concurrencia: con miles de notas, hacerlo en el `viewContext` congelaría la interfaz al arrancar.
4. Llama a esa función cada vez que arranque la app. Como solo procesa las notas sin título, la primera vez rellenará todas y las siguientes no hará nada.
5. Prueba la migración con `-restaurarPunto` tantas veces como necesites hasta que funcione correctamente.

Comprueba que tras la migración:

- La app arranca enseguida, y los títulos aparecen en la lista unos instantes después, sin que se bloquee la interfaz.
- Las notas de varias líneas tienen como título su primera línea no vacía.
- Las notas vacías tienen como título "Sin título".
- Las notas siguen en sus libretas, y las secciones de la lista siguen funcionando.
- Las notas que creas o importas después de la migración tienen título.
- Si vuelves a ejecutar la app, `rellenarTitulos()` no modifica ninguna nota.

> Si los títulos no aparecen en la lista hasta que reinicias la app, revisa cómo llegan a la interfaz los cambios que se guardan en un contexto en segundo plano (sección de concurrencia en Core Data).

**Para la entrega:** ¿por qué no ha hecho falta un *mapping model*? ¿Qué ventajas e inconvenientes tiene rellenar los datos con código, comparado con calcularlos en una *migration policy* durante la migración? Piensa, por ejemplo, en un usuario que se salte una versión de la app.
