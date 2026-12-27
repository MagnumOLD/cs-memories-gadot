# Эталон параметров движения CS 1.6

**Назначение:** фиксировать численные ориентиры GoldSrc/ReGameDLL и соответствие текущей реализации Godot. Рабочая конфигурация находится в `scripts/cs16_movement_config.gd`, а алгоритм движения — в `addons/pmove/`. Приведённые ниже значения и тесты не заменяют финальную проверку на оригинальном CS 1.6 и визуальную проверку проекта на ПК.

## Геометрия игрока

Значения из ReGameDLL_CS:

| Параметр | GoldSrc Units |
|---|---:|
| Standing hull min | (-16, -16, -36) |
| Standing hull max | (16, 16, 36) |
| Standing hull size | 32 × 32 × 72 |
| Crouched hull min | (-16, -16, -18) |
| Crouched hull max | (16, 16, 32) |
| Crouched hull size | 32 × 32 × 50 |
| Standing view offset | 17 |
| Crouched view offset | 12 |
| Step size | 18 |

Crouched hull — не симметричный объём относительно origin: его верхняя граница +32, нижняя -18. Нельзя заменять его на условные 32 × 32 × 36.

Источники:
- [ReGameDLL_CS util.h](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/util.h)
- [ReGameDLL_CS pm_shared.h](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/pm_shared/pm_shared.h)

## Базовые переменные движения GoldSrc

Значения по умолчанию из ReHLDS. Серверный конфиг может переопределять их, поэтому это отправная точка, а не гарантия настроек любого конкретного сервера CS 1.6.

| Переменная | Значение по умолчанию | Назначение |
|---|---:|---|
| sv_gravity | 800 | Гравитация |
| sv_stopspeed | 100 | Минимальная скорость для наземного трения |
| sv_maxspeed | 320 | Общий предел скорости движка |
| sv_accelerate | 10 | Наземное ускорение |
| sv_airaccelerate | 10 | Ускорение в воздухе |
| sv_friction | 4 | Наземное трение |
| edgefriction | 2 | Дополнительное трение у края |
| sv_stepsize | 18 | Максимальная ступень |
| sv_wateraccelerate | 10 | Ускорение в воде |
| sv_waterfriction | 1 | Трение в воде |
| sv_maxvelocity | 2000 | Ограничение максимальной скорости |

Источники:
- [ReHLDS sv_phys.cpp](https://github.com/rehlds/ReHLDS/blob/8305936010ccd038af7665a17527df5c53965f58/rehlds/engine/sv_phys.cpp)
- [ReHLDS sv_user.cpp](https://github.com/rehlds/ReHLDS/blob/8305936010ccd038af7665a17527df5c53965f58/rehlds/engine/sv_user.cpp)
- [ReHLDS sv_main.cpp](https://github.com/rehlds/ReHLDS/blob/8305936010ccd038af7665a17527df5c53965f58/rehlds/engine/sv_main.cpp)

## Максимальная скорость по оружию

Значения GetMaxSpeed из ReGameDLL_CS, GoldSrc Units в секунду. Скорость активного оружия задаёт ограничение игрока через ResetMaxSpeed; она не равна универсальному sv_maxspeed.

| Оружие | Скорость |
|---|---:|
| AK-47 | 221 |
| AUG | 240 |
| AWP | 210; 150 в прицеле |
| Desert Eagle | 250 |
| Dual Elites | 250 |
| FAMAS | 240 |
| Five-SeveN | 250 |
| G3SG1 | 210; 150 в прицеле |
| Galil | 240 |
| Glock-18 | 250 |
| M249 | 220 |
| M3 | 230 |
| M4A1 | 230 |
| MAC-10 | 250 |
| MP5 | 250 |
| P228 | 250 |
| P90 | 245 |
| Scout | 260; 220 в прицеле |
| SG550 | 210; 150 в прицеле |
| SG552 | 235; 200 в прицеле |
| TMP | 250 |
| UMP45 | 250 |
| USP | 250 |
| XM1014 | 240 |
| Нож | 250 |
| C4 и гранаты | 250 |

Дополнительные состояния из ResetMaxSpeed:
- без активного оружия: 240;
- VIP: 227;
- freeze period: 1;
- наблюдатель: 900.

В ReGameDLL_CS также определены shield-скорости 180 для некоторых состояний ножа и гранат. Их нужно применять по конкретной логике щита, а не как общий модификатор всех оружий.

Источники:
- [ReGameDLL_CS weapons.h](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/weapons.h)
- [ReGameDLL_CS player.cpp — ResetMaxSpeed](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/player.cpp)


## Клиентская скорость ввода и клавиша ходьбы

GoldSrc client формирует командные оси из стандартных значений `cl_forwardspeed=400`, `cl_backspeed=400`, `cl_sidespeed=400`. При удержании `+speed` (в CS — Shift) клиент умножает каждую ось на `cl_movespeedkey=0.3`, затем ограничивает длину вектора через `GetClientMaxspeed()` — то есть текущий weapon maxspeed от игрового DLL.

Следствие: ходьба — это не умножение weapon maxspeed на 0.5. Одна ось даёт команду 120 Units/s; диагональная команда до ограничения имеет длину около 169.7 Units/s, если weapon maxspeed позволяет. Для обычного бега команда 400 Units/s на ось обычно ограничивается maxspeed оружия.

Источник клиентской логики и значений по умолчанию: [ValveSoftware/halflife cl_dll/input.cpp](https://github.com/ValveSoftware/halflife/blob/master/cl_dll/input.cpp). Это общий GoldSrc client source; точное соответствие оригинальному CS 1.6 клиенту ещё подлежит финальной проверке.


## Duck speed scaling

В ReGameDLL_CS `PM_Duck` умножает `cmd.forwardmove`, `cmd.sidemove` и `cmd.upmove` на `PLAYER_DUCKING_MULTIPLIER=0.333`. Это масштабирует входную команду, а не weapon maxspeed. Поэтому при crouch weapon maxspeed остаётся прежним, а фактический wishspeed уменьшается до 1/3 от команды (затем ограничивается maxspeed). В контроллере это реализовано в расчёте command wishspeed, а не в `get_max_speed`.

Источник: [ReGameDLL_CS pm_shared.cpp — PM_Duck](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/pm_shared/pm_shared.cpp).


## Duck transition timing

По ReGameDLL_CS `PM_Duck` при приседании на земле сначала начинает плавный переход eye offset через `PM_SplineFraction` длительностью `TIME_TO_DUCK=0.4s`; standing hull остаётся активным до завершения перехода. После этого включается crouched hull и origin сдвигается так, чтобы ступни остались на месте. В воздухе переход завершается сразу: hull переключается немедленно, а ступни поднимаются на 18 Units. Отпускание duck вызывает `PM_UnDuck`: при наличии headroom hull и view offset возвращаются сразу, без обратного spline; если места нет, игрок остаётся crouched. Командное замедление от duck также должно сниматься в тот же физический тик, когда отпускание отменяет незавершённый переход или успешно возвращает standing hull; если над головой недостаточно места, замедление остаётся активным вместе с crouched hull. Это отдельно покрыто в `audit_cs16_movement_config.gd`.

Источники: [PM_Duck](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/pm_shared/pm_shared.cpp), [PM_UnDuck](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/pm_shared/pm_shared.cpp).


## Edge friction

На земле `PM_Friction` проверяет точку на 16 Units вперёд по горизонтальной скорости и трассирует вниз 34 Units от нижней плоскости hull. Если земля впереди не найдена, обычный `sv_friction` умножается на `sv_edgefriction` (обычное значение 2). Это сильнее тормозит игрока у края платформы. В Godot-порту используется аналогичный луч из feet-origin позиции по collision mask карты.

Также учтены пороги GoldSrc: `PM_Friction` не обрабатывает скорость ниже 0.1 Units/s, а `PM_WalkMove` сбрасывает скорость ниже 1 Unit/s.

## Что пока нельзя фиксировать

1. ReGameDLL_CS и ReHLDS — открытые совместимые реализации, а не оригинальные бинарники Valve. Их исходники дают проверяемый эталон, но отдельные параметры ещё нужно сверить с vanilla CS 1.6.
2. Реальные серверные cvars могли отличаться из-за конфигурации сервера.
3. Коэффициент GoldSrc → Godot 0.025 измерен и подтверждён для исходной не-sky геометрии de_dust2: размеры 3 774 обычных BSP-граней сопоставлены с AABB импортированной Godot-сцены по всем трём осям. Размеры всех 189 hitbox-форм девяти классических player MDL также совпали с исходными таблицами с максимальной ошибкой 0.000008 Units. Пересчёт параметров движения использует этот коэффициент карты; положение hitboxes в анимациях, визуальные габариты моделей, оружие и руки ещё требуют проверки.
4. Формулы ускорения, friction, air control, jump impulse, duck transition и collision traces должны переноситься как алгоритм GoldSrc PMove, а не имитироваться одним набором значений CharacterBody3D.
5. Нужна отдельная проверка скоростей при ходьбе с разными оружиями, приседания, прыжка, падения, лестниц, ramp/stairs и воздушного управления.

**Текущий статус:** конфигурация и PMove-контроллер реализованы; headless-аудиты проверяют скорости, трение, ступени, прыжок, приседание и воздушное приседание. Полное совпадение с vanilla CS 1.6 и визуальное поведение на целевом ПК пока не подтверждены.

## Представление origin в feet-origin контроллере

GoldSrc player origin находится в центре standing hull, а `PmoveCharacter3D` из pmove-godot использует origin у ступней. Поэтому:

- standing feet = GoldSrc spawn origin − 36 Units по вертикали;
- standing eye from feet = 36 + 17 = 53 Units;
- при grounded duck GoldSrc origin сдвигается вниз на 18 Units, чтобы ступни остались на месте;
- crouched hull занимает 50 Units по высоте, а crouched eye от ступней = 30 Units;
- при duck в воздухе ступни поднимаются на 18 Units. Это отдельное значение `crouch_air_lift`, а не половина разницы высот hull.

Эти преобразования используются в первом прототипе. Подробности и различия upstream-библиотеки — в [PMOVE_GODOT_EVALUATION.md](PMOVE_GODOT_EVALUATION.md).


## Проверка скорости для каждого оружия

`tests/audits/audit_cs16_weapon_movement.gd` проверяет все 24 игровых оружия по значениям GoldSrc maxspeed, подтверждает применение скорости к живому контроллеру игрока, проверяет ходьбу, диагональное движение и приседание, а также scoped maxspeed и возврат к обычной скорости после выхода из прицела. Этот аудит запускается в validation workflow отдельно от конфигурационных PMove-тестов.


## Vanilla GoldSrc jump and bunnyhop parity

For the CS 1.6 target, use the pinned Valve HLSDK behavior rather than changed ReGameDLL_CS constants.

- Vanilla `PM_PreventMegaBunnyJumping`: threshold is 1.7 × active maxspeed; above it, velocity is scaled by (threshold / speed) × 0.65. The cap runs before the vertical jump impulse.
- ReGameDLL_CS changes the constants to 1.2 and 0.8; those values are not used for vanilla parity.
- Jump gravity is split: half-step before movement, half-step after movement. Ground movement zeroes vertical velocity before its ground trace.
- Runtime tests now check the first-frame vertical jump velocity and the bunnyhop threshold/cap.

The same reference also confirms that rifle `KickBack` selects moving recoil for any non-zero horizontal velocity, without a 0.001-unit dead zone.

Implementation commits: `3e9c647`, `4ca2ddb`, `f55aaa7`, `1c2501b`, `becfc1a`, `1741889`.

## Expanded PMove regression coverage — 24 December 2026

`tests/audits/audit_cs16_movement_config.gd` now checks the movement formulas directly against the pinned GoldSrc parameters:

- Ground acceleration rate and the wishspeed ceiling.
- Air acceleration's 30-Unit addspeed cap while retaining the uncapped wishspeed in the acceleration term.
- Normal ground friction, doubled edge friction, the 100-Unit stop-speed control, the 0.1-Unit velocity epsilon and the `no_friction` flag.
- Per-component `sv_maxvelocity` clamping, rather than incorrectly clamping the total velocity vector.
- Existing crouch transition, duck cancellation, blocked unduck, jump impulse and bunnyhop cap checks remain in the same audit.

The runtime PMove scene also passed its synthetic floor, 16-Unit step, jump, crouch and platform-edge checks. The complete validation workflow passed all 56 steps on commit `3d35c302f8f85d7bb24eb55b808e98dbbf3a1349` (run [51574795922](https://github.com/MagnumOLD/cs-memories-gadot/actions/runs/51574795922)).

This improves automated coverage; it does **not** establish full vanilla parity on every ramp, surface, ladder or on the real de_dust2 map. Those checks remain open, as does visual validation on the target PC.

