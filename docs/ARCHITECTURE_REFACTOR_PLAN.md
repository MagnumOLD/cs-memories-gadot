# Архитектурный рефакторинг — план выполнения

Основа: [ARCHITECTURE.md](ARCHITECTURE.md).

Рефакторинг выполняется на Godot 4.8 в основной ветке `main`. Цель — уменьшить связанность и ответственность центральных скриптов, сохранив поведение CS 1.6.

Обозначения: `[x]` — выполнено и проверено; `[~]` — выполнено частично; `[ ]` — остаётся.

## 1. Архитектурный фундамент

- [x] Зафиксировать целевые слои и правила взаимодействия.
- [x] Зафиксировать правила владения объектами, сигналов, ресурсов и будущей сетевой границы.
- [x] Добавить базовый `.gitignore` для кеша Godot и локальных сборок.
- [~] Сверить правила с каждым существующим центральным компонентом.

## 2. Игровая сессия

- [x] Вынести регистрацию buy zones и bombsites в `CS16MapGameplayZones`.
- [x] Вынести настройку солнца и map collision в `CS16MapRuntimeSetup`.
- [x] Вынести выбор команды, spawn/model selection и respawn в `CS16PlayerTeamController`.
- [x] Оставить GameSession координатором и владельцем жизненного цикла.
- [x] Вынести создание и первичную настройку игрока в `CS16PlayerFactory`.
- [x] Вынести локальную маршрутизацию клавиатурных/мышиных событий и InputMap bindings в `CS16GameInputRouter`.
- [x] Завершить разделение основных игровых команд от локального ввода через `CS16PlayerCommandProcessor`.
- [x] Проверить загрузку de_dust2, запуск, завершение и повторный запуск через CI.

## 3. Единые игровые данные

- [x] Создать `CS16ItemCatalog` для статических данных оружия и закупки.
- [x] Удалить дублирование team/category order в закупочном меню.
- [x] Добавить проверку соответствия оружейных и закупочных записей.
- [x] Перевести определения на типизированные Godot Resources: 25 ресурсов оружия и 33 ресурса закупки; каталог сохраняет совместимые словарные представления для runtime.

## 4. Оружейная система

- [x] Вынести воспроизведение звуков и reload-event scheduling в `CS16WeaponAudio`.
- [x] Сохранить публичный доступ к каталогу оружия через совместимые aliases.
- [x] Разделить стрельбу, перезарядку, боезапас, разброс, отдачу, режимы и инвентарь на самостоятельные компоненты с `CS16WeaponController` в роли фасада.
- [x] Проверить ключевые оружейные сценарии текущими gameplay-аудитами.
- [x] Сохранить оставшуюся координационную логику в фасаде; специализированные операции делегируются компонентам.
- [x] Не включать полный аудит арсенала в текущий этап; он остаётся отдельной будущей задачей.

## 5. Интерфейс

- [x] Вынести динамический прицел в `CS16Crosshair`.
- [x] Сохранить отдельные компоненты радара и scoreboard.
- [x] Добавить публичный API выбора команды вместо вызовов приватного метода из GameSession.
- [x] Разделить главное меню, настройки (`CS16OptionsController`), HUD (`CS16HUD`) и меню закупки на самостоятельные компоненты.
- [x] Передать UI настроек, rebinding и persistence в `CS16OptionsController`.

## 6. Зависимости игровых систем

- [x] Убрать обращения RoundController к приватным методам GameSession; использовать сигналы.
- [x] Передавать world root явно в BombController и GrenadeController.
- [x] Убрать приватные межсистемные вызовы для выбора команды и обновления меню закупки.
- [~] Проверить и уменьшить оставшиеся динамические вызовы и зависимости от SceneTree/родителя.

## 7. Граница будущей сети

- [x] Зафиксировать в архитектурной документации целевую границу будущего сетевого слоя.
- [x] Вынести локальный event routing и mouse-look из GameSession в `CS16GameInputRouter`.
- [x] Ввести типизированный контракт `CS16PlayerCommand` и исполнитель `CS16PlayerCommandProcessor`; локальный ввод отправляет игровые намерения без прямого вызова игровых методов из InputRouter.
- [x] Определить контракт команд игрока для действий, PMove movement и view-angle deltas; сетевой transport, authoritative snapshot/replication и server validation остаются за пределами текущего рефакторинга.
- [x] Не добавлять транспорт, репликацию и мультиплеер в текущем рефакторинге.

## 8. Организация исходного кода

- [x] Добавить базовый `.gitignore`.
- [x] Разнести runtime, аудиты, визуальные тесты и инструменты по `scripts/`, `tests/` и `tools/`.
- [x] Переместить 59 audit-скриптов, 8 визуальных проверок и 14 инструментов; обновить workflow и пути запуска.
- [x] Сверить дублирование: gameplay audits централизованы в core workflow; player workflow оставляет проверки моделей/анимаций/спавна, portable build — уникальные map/package checks. Удалён отдельный workflow, повторявший три inventory/C4 проверки.

## 9. Проверка и стабилизация

- [x] Импорт проекта в Godot 4.8.
- [x] Headless gameplay-core audits.
- [x] Player prototype audits на authored de_dust2.
- [x] Windows x64 export.
- [x] Portable Godot project package.
- [x] Регрессия меню, выбора команды, de_dust2, оружия, закупки, раундов, C4, HUD, радара и движения.
- [x] Проверка независимости GameSession от de_dust2.
- [x] Inventory/C4 сценарии проходят в gameplay-core workflow; отдельный дублирующий workflow удалён.

## 10. Документация

- [x] Зафиксировать архитектурные принципы.
- [x] Описать уже выделенные компоненты.
- [x] Обновить карту систем, командной границы, typed data и публичных интерфейсов.
- [x] Документировать typed weapon/buy Resources и совместимые runtime dictionary views.
- [x] Зафиксировать сетевые границы и оставшиеся ограничения.

## Итоговая проверка — 27.12.2026

Последний кодовый HEAD: `3c0639cef088847006512febd4b70ea60c6f3dbe`.

На этом HEAD успешно завершились 4/4 актуальных workflow:
- Validate CS16 gameplay core.
- Validate CS16 player prototype on authored map.
- Build portable Godot project.
- Build Windows portable game.

Дополнительная dependency audit проверила 67 GDScripts: статических preload-циклов нет, все scene script references разрешаются, runtime не зависит от `tests/` или `tools/`. Audit команд проверил DTO, отказ при некорректном контексте, PMove movement dispatch и mouse-look dispatch. В логах CI GDScript parse/runtime warnings не обнаружены.

В headless CI остаются engine-level сообщения импортера/рендерера и ObjectDB leak warnings; они не являются GDScript warnings и не скрываются этим планом. Требуется отдельный ручной запуск пользователем на целевой Windows-машине — CI export и headless audits его не заменяют.

## Завершённые этапы утверждённого плана

1. **GameSession:** координатор, PlayerFactory, InputRouter и отдельные map/team/runtime components.
2. **WeaponController:** facade с отдельными fire, reload, ammo, spread, recoil, mode и inventory components.
3. **UI:** отдельные MainMenu, Options, HUD, BuyMenu и переиспользуемые компоненты.
4. **Typed data:** 25 weapon Resources и 33 buy-item Resources; совместимые словарные API сохранены.
5. **Multiplayer preparation:** typed player-command boundary и локальный PMove input adapter; сетевой транспорт, authoritative snapshots и replication не реализованы.
6. **Tests/tools:** runtime, audits, visual diagnostics и development tools разнесены по каталогам; workflow paths обновлены; повторяющиеся проверки централизованы.
7. **Documentation/final validation:** публичные интерфейсы и архитектура описаны, статические зависимости проверены, Godot 4.8 headless checks и Windows export прошли.

Полный аудит всех 12 основных видов оружия по-прежнему отложен отдельно. Ручная проверка игры на физической Windows-системе также остаётся за пользователем.
