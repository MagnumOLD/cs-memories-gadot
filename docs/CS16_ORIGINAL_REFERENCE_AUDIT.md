# Аудит оригинальных материалов Counter-Strike 1.6

**Дата первичной повторной проверки:** 24 декабря 2026 года  
**Проект:** Counter-Strike: Memories, Godot 4.8  
**Ветка:** `main`, исходное состояние `43ce8a14eec42a4e0a7f3e1737a318d022a7ecf1`

## 1. Источник и целостность архива

Оригинальный архив повторно получен из GitHub Actions artifact:

- Workflow run: [51454959166](https://github.com/MagnumOLD/cs-memories-gadot/actions/runs/51454959166)
- Artifact: `dropmefiles-cs16-original`, ID `17713982256`
- Срок хранения на момент проверки: до 30 декабря 2026 года.
- Внешний ZIP: 425 251 157 байт.
- SHA-256 внешнего ZIP: `fe78f68b3822d7b69dd04f694c558e94f33e552cf69357b7d0a8d9746c88e19d`.
- Внутри находится `hl.zip`, размер 427 136 951 байт.
- SHA-256 вложенного `hl.zip`: `87568a827adfa00dae196333419809c27dbb28f3c335d1a395a920dee30f12d2`.

Вложенный архив содержит 5 623 ZIP-записи, из них 5 493 файла; суммарный распакованный размер — 808 025 514 байт.

### Основные типы файлов

| Тип | Количество |
|---|---:|
| WAV | 2 926 |
| TGA | 619 |
| MDL | 502 |
| SPR | 455 |
| BMP | 205 |
| TXT | 186 |
| RES | 142 |
| BSP | 150 |
| CFG | 35 |
| WAD | 31 |

Это не только набор игровых моделей. В архиве есть значительная часть конфигураций, интерфейсных описаний и исходных данных, по которым можно восстановить структуру и правила работы оригинальной игры.

## 2. Что действительно находится в архиве

### Модели и карты

- Девять каталогов классических моделей игроков: восемь обычных моделей CT/T и отдельная VIP-модель. VIP не использовать в Counter-Strike: Memories.
- Модели оружия, гранат, C4, экипировки, объектов окружения и другие MDL.
- BSP-карты, включая de_dust2, Inferno и другие карты из комплекта.
- WAD-текстуры и BMP-обзоры карт.
- Спрайты HUD, оружия, прицелов и игровых состояний.

Девять player MDL уже проверены в проекте и побайтно совпадают с источником согласно существующему `docs/RESOURCE_AUDIT.md`. Повторный импорт этих файлов не требуется.

### Звуки и материалы

- Оригинальные WAV для оружия, игроков, радио, окружения и интерфейсных событий.
- `hl/cstrike/sound/materials.txt` — таблица типов поверхностей, используемая GoldSrc для выбора звуков шагов.
- `hl/cstrike/sound/sentences.txt` — словарь/описания голосовых фраз и их составных элементов.

### Интерфейс и настройки

Подтверждены реальные файлы интерфейса:

- `hl/cstrike/resource/GameMenu.res` — меню Counter-Strike: продолжить, отключиться, список игроков, новая игра, поиск серверов, настройки и выход.
- `hl/cstrike/resource/UI/BuyMenu.res`, `MainBuyMenu.res` и отдельные панели категорий — структура меню закупки.
- `hl/cstrike/classes/*.res` — макеты карточек оружия/экипировки и их информационных панелей. Это именно интерфейсные макеты, а не полный источник баллистических параметров.
- `hl/cstrike/resource/UI/ScoreBoard.res` — компоновка таблицы результатов.
- `hl/valve/resource/OptionsSubVideo.res`, `OptionsSubAudio.res`, `OptionsSubMouse.res`, `OptionsSubKeyboard.res` — структура вкладок настроек базового GameUI.
- `hl/valve/resource/GameMenu.res` — базовая структура меню Half-Life/GameUI.
- `hl/cstrike/sprites/hud.txt` — имена и координаты HUD-элементов в спрайт-листах для разных размеров интерфейса.
- `hl/cstrike/config.cfg`, `hl/valve/gfx/shell/kb_def.lst`, `kb_act.lst` — стандартные назначения клавиш и названия действий.

В оригинальном CS-меню есть пункты сетевой игры. В нашем меню они не должны появляться как работающие функции, пока соответствующий режим действительно не реализован. Структуру и визуальные принципы можно изучать отдельно от состава доступных пунктов.

### Конфигурации и описания карт

- `hl/cstrike/config.cfg` содержит стандартные назначения клавиш: B — закупка, Z/X/C — три радиокатегории, M — выбор команды, O — меню экипировки, H — командное меню, TAB — таблица результатов и другие.
- `hl/cstrike/maps/de_dust2.txt` описывает сценарий Bomb/Defuse и две бомбовые цели.
- `hl/cstrike/overviews/de_dust2.txt` содержит параметры обзора карты: zoom 1.50, origin -223 1097 -192, без поворота, слой высоты -192.

## 3. Проверка таблицы материалов

Файл `hl/cstrike/sound/materials.txt` содержит категории поверхностей:

- M — metal;
- V — ventilation;
- D — dirt;
- S — slosh/liquid;
- T — tile;
- G — grate;
- W — wood;
- P — computer;
- Y — glass;
- N — snow;
- X — grass.

В комментариях оригинального файла указано, что используется только первые 12 символов имени текстуры. В ReGameDLL функция `PM_InitTextureTypes` читает именно `sound/materials.txt`, сортирует имена и ищет тип по первым 12 символам; `PM_CatagorizeTextureType` получает имя текстуры трассировкой поверхности под игроком, а затем выбирает тип шага.

**Важное подтверждение:** файл `data/cs16_materials.txt` в нашем репозитории совпадает с оригинальным `hl/cstrike/sound/materials.txt` побайтно. Git blob SHA исходного файла и файла проекта одинаковый: `c79ef244070d71fc8e448f4cba09723ad4a832d9`. Система `CS16SurfaceQuery` уже загружает эту таблицу и строит collision proxies для неметаллических/небетонных поверхностей. Это существующую реализацию не нужно переписывать; её нужно сверять с оригинальным алгоритмом и тестировать на реальной карте.

## 4. Чего в архиве нет

Внутри `hl.zip` не обнаружены исходные файлы программного кода `.c`, `.cpp`, `.h`, `.cs`, `.gd` или `.py`. Присутствуют скомпилированные бинарные модули Windows/Linux/macOS (DLL/SO/dylib), но они не заменяют исходники и не дают удобного/надёжного описания внутренней логики.

Поэтому разделяем источники:

1. **Сам архив** — точные игровые ресурсы, конфигурации, интерфейсные макеты, карты, звуки и таблицы.
2. **Valve HLSDK** — открытая база GoldSrc/Half-Life: движение, общая система оружия, игрок, HUD и базовая логика движка.
3. **ReGameDLL_CS** — открытая реализация логики Counter-Strike: оружие, C4, раунды, экономика, гранаты, player state и расширенный PMove.

ReGameDLL_CS — не оригинальный закрытый код Valve. Это community reimplementation с собственными исправлениями и расширениями. Его нужно использовать как подробный технический источник, отдельно проверяя отличия от vanilla CS 1.6 и не перенося автоматически поведение, помеченное как ReGameDLL fix/addition.

## 5. Проверенные открытые исходники

На момент проверки зафиксированы следующие версии:

- [ValveSoftware/halflife](https://github.com/ValveSoftware/halflife/tree/b1b5cf5892918535619b2937bb927e46cb097ba1), commit `b1b5cf5892918535619b2937bb927e46cb097ba1` — HLSDK, обновление после Steam-патча от 2 октября 2024 года.
- [rehlds/ReGameDLL_CS](https://github.com/rehlds/ReGameDLL_CS/tree/856e0d2361cf1f07bc004ad1c7f9aa3871030d33), commit `856e0d2361cf1f07bc004ad1c7f9aa3871030d33`.

Ключевые файлы ReGameDLL_CS для дальнейшей сверки:

- [AK-47](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/wpn_shared/wpn_ak47.cpp)
- [AWP](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/wpn_shared/wpn_awp.cpp)
- [C4](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/wpn_shared/wpn_c4.cpp)
- [Раунды и экономика](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/multiplay_gamerules.cpp)
- [Игрок и его состояния](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/player.cpp)
- [PMove и поверхности](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/pm_shared/pm_shared.cpp)
- [Smoke grenade](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/wpn_shared/wpn_smokegrenade.cpp)

## 6. Первые технические наблюдения

Это пока не полный аудит всех механик, а подтверждённые ориентиры для следующих этапов:

1. **AK-47:** spread выбирается отдельно для воздуха, быстрого движения по земле и остальных состояний; точность зависит от счётчика выстрелов, кубической формулы и верхнего ограничения. Нельзя проверять только одно значение разброса без учёта состояния игрока.
2. **C4:** оригинальный код требует нахождения в bomb zone и на земле, запускает отдельное состояние arming, замораживает перемещение игрока, показывает progress bar и отменяет установку при нарушении условий или отпускании атаки. Нужно сверить текущую реализацию по каждому условию, а не только по длительности установки.
3. **Раунды:** оригинальная система управляется параметрами mp_roundtime, mp_c4timer, mp_freezetime и другими cvars; награды разделены по типам исходов. Текущие упрощённые правила проекта нужно сравнить с используемыми нами режимом и настройками.
4. **Поверхности:** материал определяется по имени текстуры BSP, а не по произвольному визуальному цвету/материалу. Уже импортированная таблица — точный оригинал.
5. **Настройки и управление:** архив даёт конкретную структуру стандартных вкладок и биндов, на которые можно опереться при проектировании игрового меню. При этом пункты и команды должны соответствовать реально реализованным функциям.

## 7. Первые исправления по результатам сверки

### C4: установка должна быть удерживаемым действием

В ReGameDLL `CC4::PrimaryAttack` подтверждены требования: игрок должен находиться в bomb zone и на земле; при начале установки запускается arming sequence, скорость игрока ограничивается до 1 GoldSrc unit/s; отпускание primary attack отменяет установку. Уход из зоны или потеря допустимого состояния также прерывает процесс.

При сравнении с первоначальной версией проекта обнаружены три пропуска: не проверялось состояние grounded, установка продолжалась после отпускания ЛКМ, скорость игрока не блокировалась. Исправлено:

- `ecfe17d` — проверка земли, удерживаемое состояние установки, блокировка движения и восстановление скорости при завершении/отмене.
- `07a7b52` — передача отпускания ЛКМ из игрового ввода в C4-контроллер.
- `24b9f79` — аудит C4 расширен проверками airborne rejection, движения во время установки, отмены по отпусканию ЛКМ и восстановления скорости.

### AK-47: тесты разброса по состояниям

Реализация `_calculate_spread()` уже повторяла условия из `CAK47::PrimaryAttack`, но существующий регрессионный аудит проверял главным образом значения конфигурации и первый выстрел. Добавлены отдельные проверки:

- неподвижный игрок;
- ровно 140 GoldSrc units/s — порог ещё не активирует штраф движения;
- скорость выше 140 units/s;
- игрок в воздухе;
- неподвижный игрок в приседе.

Изменение аудита: `c800045`. Оно проверяет существующий алгоритм, а не меняет игровой баланс.

**Статус:** изменения отправлены в GitHub Actions для полной повторной проверки; до завершения workflow эти новые проверки не считаются пройденными.

### Оружие: подтверждённые расхождения и исправления

В первом проходе проверены `PrimaryAttack` всех 12 поддерживаемых типов оружия по исходникам ReGameDLL_CS. Выявлены и исправлены следующие расхождения:

1. **AWP:** оригинал использует базовый spread 0.001 при неподвижной стойке и 0.0 в приседе; при стрельбе без оптики добавляет 0.08. В проекте стоячая базовая величина 0.001 отсутствовала.
2. **SG550:** при движении оригинальный spread равен 0.15 без множителя точности; в воздухе, приседе и неподвижной стойке используются формулы с `1 - accuracy`. Кроме того, spread рассчитывается по прежней точности до обновления `m_flAccuracy` внутри `SG550Fire`.
3. **USP и Glock-18:** исходный `PrimaryAttack` формирует spread на основе текущей точности, а `USPFire/GLOCK18Fire` обновляют точность уже после передачи spread. В проекте обновление выполнялось раньше расчёта spread. Также оригинал считает любое ненулевое горизонтальное движение движением, а не использует минимальный порог 0.01.
4. **Glock-18 burst:** первый выстрел использует обычную формулу режима burst, но два последующих выстрела из `FireRemaining` используют фиксированный spread 0.05.
5. **FAMAS burst:** два последующих выстрела используют сохранённый `m_fBurstSpread` первого выстрела, а не пересчитывают разброс по текущему положению игрока.

Исправления:

- `991e7e6` — AWP stationary/crouched spread, SG550 moving spread и порядок обновления точности USP/Glock-18/SG550.
- `549e1de` — регрессионные проверки AWP, SG550, USP и Glock-18, включая порядок вычисления spread и обновления точности.
- `515a303` — фиксированный follow-up spread Glock-18 и сохранение исходного spread FAMAS burst.
- `682cc1d` — проверки обоих типов burst по исходному поведению `FireRemaining`.
- `c800045` — отдельные проверки AK-47 для стоячего положения, порога 140 units/s, движения, воздуха и приседа.

Полная CI-проверка после этих изменений прошла успешно: workflow run [51502977123](https://github.com/MagnumOLD/cs-memories-gadot/actions/runs/51502977123). В ней успешно выполнены weapon balance, pistol gameplay, rifle gameplay, complete armory gameplay, C4, round, movement и остальные подключённые аудиты.

Дополнительные исходные файлы для burst-поведения:

- [Glock-18](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/wpn_shared/wpn_glock18.cpp)
- [FAMAS](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/wpn_shared/wpn_famas.cpp)
- [FireRemaining](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/weapons.cpp)

### Оружие: recoil, idle recovery и reload

Дополнительно сверены базовый `CBasePlayerWeapon::ItemPostFrame`, `KickBack`, клиентский punch decay и индивидуальные reload-функции.

- Для шести автоматических винтовок (`AK47`, `M4A1`, `Galil`, `FAMAS`, `AUG`, `SG552`) оригинал использует `m_bDelayFire`: после отпускания атаки ждёт 0.4 секунды, затем уменьшает `m_iShotsFired` на единицу каждые 0.0225 секунды; при отпускании счётчик ограничивается 15.
- Прежние индивидуальные `accuracy_reset_delay` были неточным приближением и удалены. Теперь восстановление счётчика следует исходной последовательности.
- В vanilla-поведении кэшированный `m_flAccuracy` не сбрасывается автоматически при достижении `m_iShotsFired == 0`. Сброс в этом месте находится под `REGAMEDLL_FIXES`; мы его не переносим, чтобы не подменять оригинальное поведение исправлением ReGameDLL. Поэтому первый выстрел после длительной паузы использует прежнюю точность, а затем оружие пересчитывает её внутри Fire.
- Reload автоматических винтовок сбрасывает `m_iShotsFired` и `m_bDelayFire`, а также точность по конкретному оружию: AK47/M4A1/Galil/SG552 → `0.2`; FAMAS/AUG → `0.0`.
- USP и Glock-18 при успешном Reload возвращают точность к стартовой; G3SG1 возвращает `m_flAccuracy = 0.2`; SG550 сохраняет текущую точность. Время последнего выстрела при Reload сохраняется.
- У каждого экземпляра оружия свой `m_flLastFire`. Теперь проект хранит timestamp отдельно для каждого оружия и восстанавливает его при holster/deploy; при этом Deploy сбрасывает точность там, где это делает оригинал.
- Reload автоматически снимает прицел у AWP, Scout, G3SG1, SG550, AUG и SG552; также отменяется отложенное возвращение зума после выстрела AWP/Scout.
- G3SG1 при Deploy/Reload получает `m_flAccuracy = 0.2`; spread первого выстрела рассчитывается по этому старому значению, а `G3SG1Fire` обновляет точность после расчёта spread. SG550 также обновляет точность после расчёта spread.
- Burst follow-up shots Glock-18/FAMAS в оригинале выполняются через `FireRemaining`: используются фиксированный Glock spread и сохранённый FAMAS spread, без повторного обновления обычного shot counter/last-fire state. Проект сохраняет эту отдельную последовательность.
- Camera punch decay переведён с разных линейных скоростей для оружия на векторное затухание HLSDK: `length -= (10 + length * 0.5) * frame_time`, с сохранением направления.

### Reload sound events from original MDL

Из всех 12 оригинальных `v_*.mdl` извлечены sequence descriptors и события `mstudioevent_t` типа `5004/0`. Результат сохранён в `data/cs16_weapon_reload_events.json`: исходная модель, Git blob SHA, sequence, FPS, frames, duration, frame и точное время каждого звукового события.

Общий midpoint в 55% времени перезарядки удалён. Теперь звуки запускаются по времени исходной анимации, а не по условному проценту игрового reload timer. Все WAV из событий проверены и присутствуют в проекте.

| Оружие | Оригинальные события, секунды от начала анимации |
|---|---|
| Glock-18 `reload` | clipout 0.457; clipin 1.371; slide 1.771 |
| Glock-18 `reload2` | clipout 0.367; clipin 1.067; slide 1.433 |
| USP | clipout 0.459; clipin 1.081; slide 2.216 |
| AK-47 | clipout 0.351; clipin 1.541 |
| M4A1 | clipout 0.676; clipin 1.432; bolt 2.378 |
| Galil | clipout 0.429; clipin 1.343; bolt 1.857 |
| FAMAS | clipout 0.500; clipin 1.567; forearm 2.167 |
| AUG | bolt 0.250; clipout 1.250; clipin 2.200; slap 2.800 |
| SG552 | clipout 0.432; clipin 1.649; bolt 2.432 |
| AWP | clipout 0.867; clipin 1.767 |
| Scout | clipout 0.433; clipin 1.233 |
| G3SG1 | slide 0.533; clipout 1.800; clipin 2.833; slide 3.867 |
| SG550 | clipout 0.786; clipin 1.643; bolt 2.929 |

USP/M4A1 используют `reload` или `reload_unsil` в зависимости от глушителя; события в этих вариантах совпадают. Glock-18 случайно выбирает `reload` или `reload2`, как оригинальный код. Игровая блокировка остаётся отдельной: она задаётся исходным `*_RELOAD_TIME` из `weapons.h`, а не длиной MDL-анимации. Например, у G3SG1 последний slide event идёт на 3.867 с, хотя оружие снова разрешает стрельбу через 3.5 с; если игрок стреляет или меняет оружие раньше события, оставшиеся звуки отменяются.

Реализация и регрессионные проверки:

- `2b0745b`, `26ab942` — shot-count recovery и reload state автоматических винтовок.
- `d8af99c`, `d0657ec` — отдельные last-fire timestamps и проверка holster/deploy.
- `f51c1ab`, `980d863` — точные reload accuracy reset для всех автоматических винтовок.
- `86a0274`, `a57c5ad` — снятие прицела при Reload и проверки всех scoped weapons.
- `5bae3468` — извлечение событий из 12 оригинальных MDL в reload-event manifest.
- `080afe2c`, `7dffbdcc` — выбор оригинальной reload sequence и проигрывание звуков по frame/fps.
- `5352afc4`, `4f6ac1b0`, `8ff3d8e8`, `d0b4afc8` — проверки MDL event timing, Glock reload2 и наличия WAV.
- `b93e1d9`, `f811a94` — сохранение vanilla cached accuracy и проверка первого выстрела после idle.
- `ec9a4af`, `aa52e31` — порядок обновления точности G3SG1.
- `cfdf9d4`, `8ebcb45` — векторное затухание punch angle.
- `becfc1a`, `1741889` — moving KickBack при любой ненулевой скорости.

Полная CI-проверка после MDL reload event scheduler прошла успешно: [workflow run 51509913678](https://github.com/MagnumOLD/cs-memories-gadot/actions/runs/51509913678). Windows portable-версия собрана в [run 51509913661](https://github.com/MagnumOLD/cs-memories-gadot/actions/runs/51509913661), portable project ZIP — в [run 51509913678](https://github.com/MagnumOLD/cs-memories-gadot/actions/runs/51509913678).

**Статус R2:** первичная сверка spread, shot-count recovery, reload accuracy/scope behavior, per-weapon last-fire state, burst-последовательностей, MDL reload event timing и основных recoil-переходов выполнена и покрыта тестами. Остаются дополнительные тайминги и сочетания движения/прицела.

### Движение: vanilla jump и bunnyhop

Для общих PMove-правил приоритетным эталоном является Valve HLSDK, а не изменённые значения ReGameDLL_CS.

- В Valve HLSDK `PM_PreventMegaBunnyJumping` использует `BUNNYJUMP_MAX_SPEED_FACTOR = 1.7` и множитель ограничения `0.65`. Ограничение проверяет полную скорость до добавления вертикального jump impulse.
- В ReGameDLL_CS эти значения изменены на 1.2 и 0.8. Это отличие community reimplementation; для целевого vanilla CS 1.6 используем значения Valve HLSDK.
- `PM_Jump` задаёт вертикальную скорость, затем применяется первая половина гравитации до движения; после `PM_AirMove` в `PM_PlayerMove` применяется вторая половина.
- Ранее проект применял всю гравитацию до перемещения и не имел vanilla bunnyhop cap. Теперь гравитация разделена вокруг movement step, а ограничитель выполняется до установки вертикального импульса.
- `KickBack` в оригинале выбирает moving-параметры при любой ненулевой горизонтальной скорости. В проекте был порог 0.001 GoldSrc units; он заменён на точную проверку `> 0.0`.

Исправления и проверки:

- `3e9c647` — vanilla bunnyhop cap и jump gravity.
- `4ca2ddb` — разделение гравитации до/после перемещения.
- `f55aaa7` — тесты pre-move half gravity и bunnyhop cap.
- `1c2501b` — runtime-проверка точной вертикальной скорости после первого jump tick.
- `becfc1a` — moving-state threshold для KickBack.
- `1741889` — регрессионный тест малой ненулевой скорости для recoil.

Полная проверка после этих изменений прошла успешно: [workflow run 51504077994](https://github.com/MagnumOLD/cs-memories-gadot/actions/runs/51504077994).

Источник: [Valve HLSDK pm_shared.c](https://github.com/ValveSoftware/halflife/blob/b1b5cf5892918535619b2937bb927e46cb097ba1/pm_shared/pm_shared.c).

## 8. Что уже есть в Counter-Strike: Memories

Перед повторной реализацией проверять существующие материалы проекта:

- `docs/CS16_MOVEMENT_REFERENCE.md` — эталон движения и геометрии.
- `docs/RESOURCE_AUDIT.md` — импорт моделей, анимаций, карт и ресурсов.
- `data/cs16_materials.txt` + `scripts/cs16_surface_query.gd` — оригинальная таблица материалов и её runtime-использование.
- `tests/audits/audit_cs16_*.gd` — существующие аудиты оружия, движения, гранат, C4, раундов, HUD, звука, подбора и других подсистем.

Уже выполненные проверки не повторять с нуля. Сначала сравнивать существующий аудит с эталоном и добавлять только недостающие сценарии.

## 9. Дальнейшие исследовательские пакеты

- **R1 — инвентаризация и проверка источников:** первичный проход выполнен этим документом. Осталось сформировать полный машинно-читаемый манифест ресурсов и точную матрицу «архив → проект».
- **R2 — оружие:** построчная сверка всех реализованных видов оружия, включая spread по состояниям, recoil, timing, reload, burst, silencer, scope и penetration.
- **R3 — движение:** сверка PMove-алгоритмов, ускорения, friction, air control, прыжка, duck transitions, лестниц, воды, шагов и surface traces.
- **R4 — раунды и экономика:** исходы раунда, таймеры, freeze time, C4 timer, reward account rules, loser bonus, закупка и ограничения.
- **R5 — гранаты и экипировка:** бросок, физика, fuse, HE damage, flash exposure, smoke, броня, шлем и defuse kit.
- **R6 — интерфейс:** главное меню, пауза, закупка, HUD, scoreboard, radio, выбор команды и все вкладки настроек.
- **R7 — карта:** BSP entities, spawn points, buy zones, bomb targets, collision, материалы, прострелы и overview.
- **R8 — анимации и звук:** sequence/event данные MDL, соответствия звуков событиям, шаги по материалам, радио и игровые состояния.
- **R9 — сводная матрица соответствия:** оригинал → текущая реализация → автоматический тест → статус → необходимая корректировка.

**Правило:** не переносить все содержимое архива в игру автоматически. Сначала определять назначение каждого ресурса и соответствие утверждённому объёму проекта. VIP исключён. Онлайн/серверные пункты интерфейса не показывать до их реализации.


## GoldSrc shared random primitive — 24 December 2026

Added `scripts/cs16_shared_random.gd`, a direct GDScript port of the pinned ReGameDLL_CS `UTIL_SharedRandomFloat` implementation in `regamedll/dlls/util.cpp`:

- Includes the complete 256-entry GoldSrc seed table.
- Preserves 32-bit unsigned wraparound in `U_Random`, its 28-bit return mask, the two discarded draws, and the final 16-bit fraction.
- Reinterprets the float bounds as their 32-bit IEEE-754 bit patterns before combining them with the supplied seed, matching the C++ implementation.
- Preserves the original C++ quirk where `high - low` is first converted to an unsigned integer before scaling the 16-bit sample; sub-unit ranges therefore return the lower bound.
- Regression vectors cover fixed seeds, repeatability, adjacent-seed variation, zero-width and fractional-width intervals, and the FireBullets3 four-sample composition. The audit runs in the validation workflow.

**Important boundary:** this commit implements and tests the random primitive only. It does not yet connect it to firing. The current single-player input path does not expose GoldSrc's engine-generated `usercmd.random_seed`; fabricating a seed from wall-clock time or a local counter would not establish original shot-by-shot parity. The exact FireBullets3 call order is now confirmed in pinned ReGameDLL_CS `cbase.cpp`: horizontal spread is `SharedRandomFloat(seed, -0.5, 0.5) + SharedRandomFloat(seed + 1, ...)`; vertical spread uses `seed + 2` and `seed + 3`. The new audit checks this four-sample composition against fixed expected vectors. ReGameDLL `client.cpp::CmdStart` receives the engine-generated `random_seed` and assigns it to the player. ReHLDS engine `sv_user.cpp` (pinned commit `8305936010ccd038af7665a17527df5c53965f58`) shows the normal server-side seed passed to `SV_RunCmd` as `host_client->netchan.incoming_sequence - i` for each user command in the received move packet. Lost commands without a backup are replayed with seed 0. ReHLDS then forwards this value through `CmdStart` to the game DLL. This is a server network-command sequence seed, not a local wall-clock seed or a simple global random stream. A standalone Godot client has no GoldSrc netchannel sequence, so exact vanilla shot-by-shot parity is not currently defined for offline input. Keep the helper seed-injected and deterministic; when a network/listen-server command layer is implemented, it can supply the actual per-command sequence-derived seed. Do not silently substitute wall-clock time or claim parity from a local counter.

Sources: [ReGameDLL_CS util.cpp](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/util.cpp), [cbase.cpp — FireBullets3](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/cbase.cpp), [client.cpp — CmdStart](https://github.com/rehlds/ReGameDLL_CS/blob/856e0d2361cf1f07bc004ad1c7f9aa3871030d33/regamedll/dlls/client.cpp), [ReHLDS sv_user.cpp](https://github.com/rehlds/rehlds/blob/8305936010ccd038af7665a17527df5c53965f58/rehlds/engine/sv_user.cpp).
