# Оценка pmove-godot для контроллера CS 1.6

**Проверенная версия:** upstream commit `2979d688ac2bf81b421f82e337e0d8a3de258ec2`  
**Лицензия:** MIT  
**Источник:** [alanfischer/pmove-godot](https://github.com/alanfischer/pmove-godot)

## Что подходит проекту

- Чистый GDScript, Godot 4.4+, без GDExtension и отдельной компиляции.
- `PmoveCharacter3D` построен поверх штатного `CharacterBody3D`.
- Поддерживает BoxShape3D — это позволяет задать прямоугольный player hull, а не подменять его капсулой.
- Реализованы основные GoldSrc-подобные части движения: наземное/воздушное ускорение, трение, прыжок, duck, step-up/step-down, лестницы, вода и взаимодействие с движущимися brush entities.
- Алгоритм вынесен в отдельный kernel и имеет headless-тесты upstream.

## Почему нельзя подключать без изменений

Настройки по умолчанию рассчитаны на общий Half-Life, а не на CS 1.6:

| Параметр | Upstream default | CS-ориентир из ReGameDLL_CS |
|---|---:|---:|
| Standing hull height | 72 Units | 72 Units |
| Crouched hull height | 36 Units | 50 Units |
| Standing eye from feet | 64 Units | 53 Units |
| Crouched eye from feet | 30 Units | 30 Units |
| Step height | 18 Units | 18 Units |
| Jump impulse | ~268.3 Units/s | ~268.3 Units/s |

При масштабе 0.025 эти значения можно задать в метрах, но сам коэффициент пока остаётся кандидатом.

**Обязательная адаптация duck:** upstream вычисляет воздушный подъём ног как половину разницы высот hull. Для симметричного HL hull это работает, но CS crouched hull асимметричен: standing min Z = -36, crouched min Z = -18. Оригинальный PM_Duck смещает origin вниз на 18 Units на земле и оставляет его на месте в воздухе. В feet-origin представлении это означает подъём ног на 18 Units при duck в воздухе, а не на половину разницы высот (11 Units). Нужен отдельный параметр `crouch_air_lift` и значение 18 Units.

Также нужно отдельно сверить:
- клиентскую скорость ввода: upstream нормализует диагональ и умножает maxspeed на 0.5 при walk. В проекте это заменено на raw command axes, `cl_forwardspeed=400` и `cl_movespeedkey=0.3`, после чего wishspeed ограничивается weapon maxspeed. CS `PM_Duck` также умножает сами command axes на 0.333; weapon maxspeed при этом не уменьшается;
- duck transition: upstream использует линейный `move_toward` и меняет hull сразу. В проекте добавлен CS PM_Duck spline для grounded duck (0.4s), мгновенное изменение hull в воздухе и мгновенный PM_UnDuck при наличии headroom;
- weapon-specific max speed и VIP/freeze states;
- water movement и friction;
- edge friction: в проект добавлен 16/34-Unit ground-ahead ray и множитель `sv_edgefriction=2`; геометрический результат raycast всё равно требует визуальной проверки;
- фактическое столкновение с BSP геометрией.

## Ограничение столкновений

Адаптер использует штатные Godot `move_and_slide`, `move_and_collide` и `PhysicsServer3D.body_test_motion`. Он не выполняет прямые трассировки исходных GoldSrc clipnodes/hulls. Это хороший путь для первого контроллера без runtime GDExtension, но точность столкновений на узких дверных проёмах, ступенях, скосах и brush seams должна быть отдельно подтверждена.

## Решение для первого прототипа

Рекомендуется использовать pmove-godot как основу первого одиночного контроллера, сохранив его MIT-лицензию и исходные комментарии. Подключать только необходимые single-player scripts; сетевой prediction/server слой сейчас не нужен. Сделать CS-адаптацию параметров и crouch lift отдельным небольшим патчем, не переписывая kernel целиком.

Если проверки на de_dust2 покажут расхождение collision traces с CS 1.6, отдельно оценить hop-godot/clip-hull backend. Сейчас заранее добавлять GDExtension в runtime не нужно.

**Статус:** библиотека vendored в `addons/pmove` с MIT-лицензией; CS-конфигурация и отдельный `crouch_air_lift` патч интегрированы в player prototype. Godot 4.8 headless startup проходит без ошибок и без runtime GDExtension. Проверки движения/коллизий на ПК ещё не проводились; масштаб 0.025 остаётся provisional.
