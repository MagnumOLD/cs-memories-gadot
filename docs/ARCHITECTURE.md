# Архитектура Counter-Strike: Memories

## Назначение

Документ фиксирует архитектурные границы проекта на Godot 4.8. Цель проекта — самостоятельная реализация, сохраняющая масштаб, правила и узнаваемое поведение Counter-Strike 1.6. Архитектура не должна механически копировать GoldSrc или Unity.

Этот документ описывает целевую модель и правила дальнейшего рефакторинга. Он не означает, что все перечисленные границы уже реализованы.

## Текущая исходная точка

На момент начала рефакторинга проект использует:

- `cs16_bootstrap.gd` как корневой координатор приложения;
- `game_session.tscn` / `map_preview.gd` как общую игровую сессию;
- `CS16MapDefinition` и `CS16MapManager` для описания и загрузки карт;
- отдельную сцену игрока с компонентами движения, камеры, визуальной модели, viewmodel, урона и оружейного контроллера;
- отдельные контроллеры раунда, состояния матча, закупки, C4, гранат и радио;
- программно создаваемые интерфейсные компоненты;
- PMove как отдельный модуль движения.

Главный известный риск — чрезмерная ответственность нескольких центральных скриптов. Рефакторинг должен уменьшать эту ответственность постепенно, не заменяя рабочие игровые правила.

## Реализованные границы после первого рефакторинг-прохода

Следующие компоненты уже выделены в коде:

- `CS16MapGameplayZones` — регистрация buy zones и bombsites, обработка входа/выхода игрока и восстановление нахождения в зоне.
- `CS16PlayerFactory` — создание сцены игрока, применение начальной конфигурации движения, подключение урона, оружия, гранат, камеры и callback-сигналов. GameSession получает готовые ссылки на созданные компоненты.
- `CS16GameInputRouter` — локальные InputMap bindings, маршрутизация клавиатурных/мышиных событий и обработка mouse-look. Для игровых действий использует узкие callback-вызовы в GameSession; контракт сетевых команд ещё предстоит выделить отдельно.
- `CS16MapRuntimeSetup` — выбор динамического солнца, настройка GoldSrc sun materials и map collision adjustments.
- `CS16PlayerTeamController` — выбор команды, модель, спавн, регистрация игрока в группах и респавн раунда.
- `CS16RoundController` — запрашивает очистку выброшенных предметов и респавн через сигналы, не обращаясь к приватным методам GameSession.
- `CS16ItemCatalog` — единый модуль статических данных оружия и закупки; тест проверяет соответствие игровых и закупочных записей.
- `CS16WeaponAudio` — воспроизведение звуков оружия и расписание reload-анимационных событий.
- `CS16Crosshair` — самостоятельный компонент отрисовки и динамики прицела.
- `CS16BombController` и `CS16GrenadeController` получают явную ссылку на world root для создания мировых объектов.

Это первый проход, а не окончательная архитектура. GameSession, BuyMenu и MainMenu всё ещё содержат обязанности, которые будут разделяться в следующих проходах.

## Целевые архитектурные слои

### 1. Application

Отвечает за жизненный цикл приложения:

- запуск главного меню;
- создание и уничтожение игровой сессии;
- настройку окна и корневого viewport;
- переключение между меню и матчем;
- глобальные настройки приложения.

Application не реализует стрельбу, экономику, раунды или правила карты.

### 2. Game Session

Представляет одну загруженную игровую сессию:

- получает выбранные правила и определение карты;
- создаёт и связывает компоненты сессии;
- владеет временем жизни карты и локальной игровой сцены;
- координирует переходы между состояниями запуска и завершения.

Game Session не должна содержать реализацию всех подсистем. Она не должна быть универсальным сервис-локатором.

### 3. World

Отвечает за игровое пространство:

- загрузку и выгрузку карты;
- регистрацию игровых зон;
- точки появления и геометрию;
- запросы к поверхностям;
- мировые предметы и объекты окружения.

Данные конкретной карты должны оставаться в ресурсах карты, а не в условных ветках общей игровой логики.

### 4. Player

Игрок строится из компонентов с ограниченной ответственностью:

- движение и обработка команд перемещения;
- камера и обзор;
- визуальная модель и анимации;
- здоровье, броня и получение урона;
- инвентарь;
- оружейное поведение;
- локальный ввод и представление игрока.

Компоненты игрока не должны напрямую владеть состоянием матча или экономикой.

### 5. Match Systems

Самостоятельные системы правил матча:

- команды и выбор моделей;
- состояние матча;
- раунды и условия победы;
- экономика и закупка;
- бомба;
- гранаты;
- правила урона и игровые события.

Эти системы работают с игровыми данными и передают изменения через явные методы и сигналы. Они не должны управлять интерфейсом напрямую.

### 6. Presentation

Отвечает только за отображение и пользовательское взаимодействие:

- главное меню и меню паузы;
- HUD;
- радар;
- таблицу счёта;
- меню закупки и выбора команды;
- прицел и индикаторы.

Presentation отображает состояние игровых систем и отправляет команды намерения. UI не является источником истины для денег, боеприпасов, команды или состояния раунда.

### 7. Data / Resources

Неизменяемые или конфигурируемые определения:

- карты;
- оружие и его параметры;
- экипировка и цены;
- игровые режимы и правила;
- конфигурация движения;
- визуальные и звуковые ссылки.

Для типизированных редакторских данных предпочтительны Godot `Resource`. Изменяемое состояние матча не следует хранить в общих ресурсах, разделяемых несколькими экземплярами.

### 8. Future Networking Boundary

Сетевой слой в рамках текущего рефакторинга не реализуется. Архитектура должна позволять в будущем добавить:

- авторитетного хоста/сервера;
- передачу команд игроков;
- репликацию подтверждённого игрового состояния;
- создание и удаление сетевых сущностей;
- обработку задержек и предсказание там, где это необходимо.

Правила игры не должны зависеть от того, поступила команда от локального ввода или по сети. Но не нужно вводить абстрактный сетевой интерфейс в каждый скрипт до появления реального сетевого сценария.

## Правила взаимодействия

1. Владение временем жизни объекта должно быть явным: сцена или компонент, который создаёт объект, отвечает за его освобождение.
2. Межсистемные зависимости передаются через типизированные ссылки или узкие интерфейсы.
3. Сигналы используются для уведомления о факте, а не как скрытая замена прямым вызовам команд.
4. Не использовать приватные методы соседних объектов как публичный API.
5. Не полагаться на фиксированную глубину дерева через `get_parent()` для получения важных зависимостей.
6. Поиск через группы SceneTree допустим для обнаружения мировых объектов, но не как основной способ связи обязательных компонентов.
7. Autoload разрешён для действительно глобального состояния/сервисов приложения, но не для каждой игровой подсистемы.
8. Игровые данные имеют один авторитетный источник. UI и контроллеры не должны дублировать каталоги цен и характеристик.
9. Сцены должны иметь явные точки конфигурации и не зависеть от порядка случайной загрузки.
10. Локальный ввод, игровые правила и визуальное представление должны быть разделены настолько, насколько это оправдано текущими требованиями.

## Правила данных оружия

Определение оружия должно быть единым источником статических характеристик:

- стабильный идентификатор;
- отображаемое имя и категория;
- доступность командам;
- цена;
- параметры магазина и запасных патронов;
- режимы стрельбы;
- урон, дальность, разброс и отдача;
- ссылки на модели, анимации и звуки.

Текущее состояние экземпляра оружия (патроны в магазине, таймер перезарядки, выбранный режим и т.п.) не должно храниться в общем ресурсе определения. Оно принадлежит конкретному игроку/экземпляру.

## Правила рефакторинга

- Сначала изучить потребителей и тесты компонента.
- Перемещать ответственность небольшими законченными изменениями.
- Не менять игровой баланс, тайминги, ввод, анимации и визуальные параметры без отдельной необходимости.
- Не создавать класс только ради переноса нескольких строк.
- Не добавлять Autoload без доказанной глобальной ответственности.
- Сохранять текущие публичные точки интеграции, пока все потребители не переведены.
- После каждого крупного этапа выполнять headless-проверки, профильные аудиты и Windows export.
- Не считать успешный импорт проекта доказательством корректности игрового поведения.

## Целевая организация исходного кода

Структура ниже — логическая цель. Фактическое перемещение файлов выполняется постепенно и только после обновления всех ссылок, preload, тестов и CI.

```text
res://
  application/
    bootstrap/
    menus/
    settings/
  game/
    session/
    match/
    rounds/
    teams/
    economy/
  player/
    movement/
    combat/
    inventory/
    presentation/
    components/
  weapons/
    data/
    controllers/
    effects/
  world/
    maps/
    items/
    grenades/
    bomb/
  ui/
    hud/
    radar/
    scoreboard/
    menus/
  audio/
  resources/
  tests/
  tools/
  addons/
```

## Критерии готовности архитектуры

- центральные координаторы не содержат реализации всех игровых систем;
- статические данные оружия и экипировки имеют единый источник истины;
- UI не владеет игровыми данными;
- обязательные зависимости передаются явно;
- игровые системы не зависят от конкретного родителя в SceneTree;
- локальный ввод отделён от правил игры;
- тесты и CI покрывают ключевые границы;
- de_dust2 и существующие игровые механики проходят регрессионную проверку;
- будущая сетевая авторитетность может быть добавлена без переписывания всех игровых систем.


## Player command boundary (implemented)

Local input is translated into a typed `CS16PlayerCommand` intent. `CS16GameInputRouter` owns event interpretation and submits intents to `CS16PlayerCommandProcessor`; the processor executes the same intent contract without knowing whether it originated from keyboard/mouse input or a future host transport.

The initial command set covers interaction, dropping, grenade cycling, reload, primary/secondary attack, primary-attack release, night-vision toggle and normalized view-angle deltas. Mouse sensitivity, inversion, filtering and debug-camera movement remain local input/presentation concerns; the processor receives look deltas already converted to radians. The command DTO contains only an enum action and a Vector2 payload for look input; it deliberately contains no InputEvent, device identity, NodePath or scene reference.

The processor still receives typed local-system dependencies through `CS16GameInputContext`. This is an application boundary, not a network protocol: authority validation, player identity, sequencing, rate limits, serialization/versioning, authoritative match snapshots and replication remain future work. PMove now runs with `read_input = false` for the GameSession player. `CS16LocalPlayerInputAdapter` samples the configured InputMap before the player physics tick and submits movement axes plus jump/crouch/walk flags through the same command processor; the processor writes those values to PMove's existing public command properties. The movement kernel itself remains unchanged.


## Repository layout

- `scripts/` — runtime classes and gameplay systems only.
- `tests/audits/` — headless gameplay, data, map, import and model audits.
- `tests/visual/` — screenshot/render diagnostics and isolated visual experiments.
- `tools/godot/` — Godot editor/export/rebuild helpers.
- `tools/python/` — asset import, model patching, BSP inspection and sharing utilities.

GitHub Actions invoke tests and tools from these locations. Runtime scenes and scripts do not depend on test folders.


## Public command and data APIs

- `CS16PlayerCommand`: intent DTO with `Action`, `MovementButton`, `move_input`, `buttons` and radian `look_delta`. It carries no input event or scene reference.
- `CS16PlayerCommandProcessor.configure(context)` binds the session's typed dependencies; `submit(command)` validates and applies one intent. Local and future host transports use the same entry point.
- `CS16LocalPlayerInputAdapter.configure(player, processor)` is the only GameSession movement adapter that samples InputMap. It submits movement axes and jump/crouch/walk flags before PMove's physics tick.
- `CS16WeaponData.to_dictionary()` and `CS16BuyItemData.to_dictionary()` expose compatibility dictionaries for existing gameplay APIs; the `.tres` resources remain the editable source of truth.
- `CS16ItemCatalog.get_weapon_resource(id)` and `get_buy_item_resource(id)` expose typed definitions when callers need Resource data instead of a compatibility dictionary.

Static preload-cycle and stale scene-script checks are run by `tests/audits/audit_runtime_dependency_graph.py` in the gameplay-core workflow.
