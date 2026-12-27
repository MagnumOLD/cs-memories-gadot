# Аудит камеры игрока и first-person viewmodel GoldSrc

**Дата:** 25 декабря 2026 года  
**Проект:** Counter-Strike: Memories, Godot 4.8  
**Ветка:** `main`

## 1. Эталонные источники

Основной источник для клиентской камеры — [ValveSoftware/halflife: cl_dll/view.cpp](https://github.com/ValveSoftware/halflife/blob/master/cl_dll/view.cpp). Это исходник базового клиента GoldSrc/Half-Life, а не полный исходник Counter-Strike 1.6. Поэтому общую последовательность вычислений можно переносить непосредственно, а CS-специфические значения и отличия необходимо сверять отдельно.

Для CS-специфических значений используются:
- [ReGameDLL_CS pm_shared.h](https://github.com/rehlds/ReGameDLL_CS/blob/master/regamedll/pm_shared/pm_shared.h) — CS-specific значения `PM_VEC_VIEW`, `PM_VEC_DUCK_VIEW` и hull mins. Это reverse-engineered реализация, не оригинальный исходник Valve.
- исходные MDL и BSP из пользовательского `hl.zip`.

## 2. Подтверждённый алгоритм GoldSrc

### Камера мира

В `V_CalcNormalRefdef()` порядок принципиально такой:

1. Получить симулированную позицию игрока `simorg`.
2. Рассчитать `V_CalcBob()`.
3. Добавить bob к вертикальной позиции камеры.
4. Добавить `viewheight` — высоту глаз, переданную системой движения.
5. Применить shake и view roll.
6. Применить остальные предусмотренные движком коррекции.

Следовательно, камера — это не просто постоянный локальный offset на персонаже. Её высота следует состоянию движения, а bob является отдельной добавкой.

### Алгоритм `V_CalcBob()`

В базовом коде Valve используются:
- `cl_bobcycle = 0.8`;
- `cl_bobup = 0.5`;
- `cl_bob = 0.01`;
- горизонтальная скорость, без вертикальной составляющей;
- коэффициенты `0.3 + 0.7 * sin(cycle)`;
- ограничение результата от -7 до +4 GoldSrc units;
- во время нахождения в воздухе возвращается предыдущее значение bob.

Это теперь реализовано в `scripts/cs16_player_camera.gd` с переводом GoldSrc units в масштаб проекта 0.025.

### Положение viewmodel

В `V_CalcGunAngle()` модель получает собственные углы:
- yaw = view yaw + crosshair yaw;
- pitch = -view pitch + 0.25 * crosshair pitch;
- дополнительные idle sway углы.

Затем в `V_CalcNormalRefdef()` оружие получает отдельный transform:
- исходная позиция — `simorg + viewheight`;
- вперёд по направлению взгляда добавляется `0.4 * bob`;
- вертикально добавляется bob;
- затем применяется базовая коррекция `-1` unit и коррекция viewsize (при стандартном viewsize 100 получается итоговый вертикальный bias +1 unit);
- к yaw, pitch и roll добавляются отдельные bob-углы: `-0.5*bob`, `-0.3*bob`, `-bob`.

Viewmodel получает собственные углы, а не просто произвольный дополнительный поворот всей сцены. Текущий код уже повторяет базовое положение и forward-bob, но точное разделение углов камеры и модели, а также bob-angle и punch/shake ещё предстоит реализовать после визуальной проверки.

В проекте убраны неподтверждённые yaw 60° / roll 20° и произвольное смещение `(0.3, -0.05, -0.5)`. Узел viewmodel теперь располагается у origin камеры с подтверждённым базовым bias +1 GoldSrc unit и forward-bob 0.4. По исходнику `alanfischer/goldsrc-godot` подтверждено, что importer преобразует вершины/кости в Godot axes и добавляет корню MDL поворот +90°. Попытка убрать этот поворот для `v_*.mdl` привела к исчезновению модели из кадра, поэтому +90° восстановлен. Найдена ещё одна пропущенная часть GoldSrc: стандартный `cl_righthand 1` зеркалит viewmodel в camera space. Теперь это реализовано горизонтальным отражением `MirrorRoot` после `PoseRoot` (`scale.x = -1`), без дополнительных yaw/roll.

## 3. Текущее состояние камеры проекта

- Масштаб BSP/игрока: 0.025 Godot units на GoldSrc unit.
- Stand hull: 72 units.
- Crouch hull: 50 units.
- Текущий stand eye height: 53 units.
- Текущий crouch eye height: 30 units.
- Горизонтальный FOV: 90°, `Camera3D.KEEP_WIDTH`.
- Камера следует `PmoveCharacter3D.eye_height`.
- Новый `CS16PlayerCamera` добавляет bob и сохраняет последнее значение в воздухе.

CS-specific значения сверены с `regamedll/pm_shared/pm_shared.h`: `PM_VEC_VIEW = 17`, `PM_VEC_DUCK_VIEW = 12`, `PM_VEC_HULL_MIN = -36`, `PM_VEC_DUCK_HULL_MIN = -18`. Поскольку Godot-проект хранит origin игрока у ног, высота глаз равна `-hull_min + view_ofs`: стоя 36 + 17 = 53 units, приседая 18 + 12 = 30 units. Текущие значения 53/30 правильные и менять их не нужно.

## 4. MDL и визуальные наблюдения

В исходном архиве подтверждены:
- `hl/cstrike/models/v_glock18.mdl`;
- `hl/cstrike/models/v_usp.mdl`;
- de_dust2 BSP.

В проекте импортированные viewmodel-сцены сохраняют преобразование осей MDL и +90° root-facing transform. Для стандартного праворукого режима добавлено camera-space X mirror на дочернем `MirrorRoot` после расчёта углов `PoseRoot` (`scale.x = -1`), соответствующее `cl_righthand 1`. Не удалять root yaw90 и не заменять mirror произвольным yaw/roll.

Существующие автоматические кадры из Godot показывают, что прежняя схема давала неправильную презентацию: оружие и руки находились слишком низко, а ориентация пистолета была неверной. Эти кадры — диагностика Godot, не эталонный скриншот оригинальной игры.

## 5. de_dust2 и солнце

В исходном `hl/cstrike/maps/de_dust2.bsp` entity `light_environment` содержит:

- origin: `-1648 -432 320`;
- angle: `43`;
- pitch: `-60`;
- `_light`: `255 255 128 70`.

Текущая функция `goldsrc_sun_ray_direction()` использует стандартное преобразование yaw/pitch: `(cos(pitch)*cos(yaw), cos(pitch)*sin(yaw), sin(pitch))`, затем переводит оси BSP → Godot. Попытка заменить его на вектор из отдельного фрагмента qrad `(cos(yaw), sin(yaw), sin(pitch))` нарушила существующий runtime-аудит направления солнца и была отменена. Нельзя переносить отдельную формулу из компилятора света без проверки всего пути преобразования.

### GoldSrc camera/viewmodel motion

`CS16PlayerCamera` теперь повторяет параметры `V_CalcBob()`: bob cycle 0.8 s, up fraction 0.5, amount 0.01, скорость в GoldSrc units/s и clamp от -7 до +4. Камера использует authoritative eye height игрока и вертикальный bob. Для strafing реализован `V_CalcViewRoll()` с GoldSrc client defaults `cl_rollangle=0.65` и `cl_rollspeed=300`.

`CS16ViewModel/PoseRoot` наследует базовые yaw/pitch/roll через родительскую `Camera3D` и добавляет только camera-relative gun-bob offsets: pitch +0.3°, yaw -0.5°, roll +1° в Godot-представлении и forward offset 0.4 × bob. Камера уже несёт вертикальный bob; viewmodel не дублирует его. Offset +1 GoldSrc unit соответствует стандартному viewsize 100 после исходного -1 и viewsize compensation +2.

Прямой перенос GoldSrc `V_CalcGunAngle` pitch inversion поверх уже camera-parented модели давал двойную компенсацию и уводил оружие за экран при взгляде вверх/вниз на 20°. Поэтому в Godot оставлено наследование базового pitch от камеры, а `PoseRoot` отвечает только за небольшие bob-углы. Автоматический аудит проверяет отсутствие двойной инверсии, bob angles, forward offset и strafe roll. Визуальный diagnostic сохраняет отдельные кадры при взгляде вверх и вниз на 20°.

### Разделение baked sun и dynamic sun

В GoldSrc importer v0.4.0 есть shader hook, который получает долю lightmap, пришедшую с неба. При обычном импорте эта маска не запекалась. Добавлен отдельный воспроизводимый workflow `.github/workflows/rebuild-de-dust2-sun-share.yml`, который временно восстанавливает три WAD из оригинального архива, импортирует BSP с shader hook и переносит sun-share atlas в производную сцену `de_dust_2_roof_sun_work.tscn`. Исходная редактируемая сцена крыш `de_dust_2_roof_work.tscn` и исходный импорт карты остаются нетронутыми.

Результат импорта de_dust2:
- 167 623 luxels с рассчитанной sun-share;
- 11 источников света;
- fitted direct sun = 0.2692;
- fitted ambient sky = 0.3104;
- point-light fit = 15.925469;
- общий sky share = 0.935.

Из fit вычисляется доля ambient sky, которую нужно оставить в baked lightmap: `0.3104 / (0.2692 + 0.3104) = 0.5355`. Поэтому shader hook сохраняет 53.55% baked sky contribution, а DirectionalLight3D добавляет fitted direct sun с energy 0.2692 и динамическими тенями. Это устраняет двойное наложение полного baked sun и полного realtime sun.

В CI подтверждено совпадение 345 map meshes; 40 удалённых sky meshes пропущены намеренно; sun-share перенесён на 345 поверхностей в один shader variant. Визуальную яркость B-site, направление теней и совпадение с оригинальным CS 1.6 ещё нужно проверить на контрольных кадрах.
## 6. FPS

Отдельный FPS-счётчик уже предусмотрен существующей настройкой меню: `show_fps` передаётся в buy HUD. Повторный счётчик не добавлять. На этапе финальной проверки проверить включение/выключение и фактическую читаемость.

## 7. Выполненные изменения

- Добавлен `scripts/cs16_player_camera.gd`: камера получает eye height от pmove и рассчитывает bob по алгоритму Valve.
- `scenes/player.tscn` подключает новый контроллер камеры.
- `scripts/map_preview.gd` больше не перезаписывает позицию камеры каждый кадр и не дублирует её FOV-настройку.
- `scripts/cs16_viewmodel.gd` убрал произвольные повороты и screen-space offset; сохранил MDL root yaw90 и добавил camera-space mirror для `cl_righthand 1`.
- `tests/audits/audit_cs16_viewmodel_runtime.gd` проверяет тип камеры, FOV, eye-height/bob placement, MDL root yaw90 и праворукое camera-space mirror.

## 8. Что осталось проверить

1. Проверить плавность CS 1.6 crouch transition и сохранение view height при прыжке/приземлении.
2. Проверить знаки и оси импортированного MDL transform по исходным bone/sequence данным и контрольному кадру оригинальной игры.
3. Реализовать раздельные углы viewmodel из `V_CalcGunAngle()`, bob-angle, punch/shake и stair smoothing после проверки знаков и CS-специфических параметров.
4. Получить автоматические кадры Godot после изменений и сравнить с достоверным кадром CS 1.6.
5. Проверить камеру на de_dust2: бег, остановка, прыжок, падение, приседание, лестницы/вода при наличии корректной тестовой геометрии.
6. Отдельно проверить направление солнца и реальные тени.
7. Запустить все CI-аудиты и Windows portable build.

Headless-аудит подтверждает математику и структуру узлов, но не заменяет визуальную приёмку в оригинальной игре и на ПК пользователя.
