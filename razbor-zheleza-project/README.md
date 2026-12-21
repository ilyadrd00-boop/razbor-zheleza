# РАЗБОР ЖЕЛЕЗА

Современный React + TypeScript + Tailwind + Supabase starter для технологического сообщества.

## Что уже реализовано в коде
- Адаптивный тёмный интерфейс с переключением светлой/тёмной темы.
- Навигация: главная, форум, новости, база знаний, чаты, профиль, уведомления.
- Регистрация, вход по email/паролю, сброс пароля, Google OAuth через Supabase Auth.
- Публикации форума в PostgreSQL, категории, комментарии, лайки.
- Профиль участника и редактирование никнейма/описания.
- Личные диалоги, сохранение сообщений и подписка Supabase Realtime.
- SQL-схема, индексы и политики RLS.
- Поиск по загруженным темам, фильтрация редакционных карточек.
- Адаптивная вёрстка и 404.

## Запуск локально
1. Установите Node.js 20+.
2. Создайте проект на https://supabase.com.
3. В Supabase → SQL Editor выполните `supabase/schema.sql`.
4. Скопируйте `.env.example` в `.env` и заполните URL проекта и anon key из Project Settings → API.
5. В терминале:
   ```bash
   npm install
   npm run dev
   ```
6. Для production-сборки: `npm run build`.

## Настройка Auth
- Supabase → Authentication → Providers → Email: включите Email provider и настройте SMTP для production.
- Для Google: создайте OAuth Client в Google Cloud Console, добавьте callback URL вида `https://PROJECT.supabase.co/auth/v1/callback` в Google OAuth client, затем внесите Client ID/Secret в Supabase → Authentication → Providers → Google.
- В Supabase → Authentication → URL Configuration добавьте локальный redirect `http://localhost:5173` и production-домен.
- Никогда не помещайте Google Client Secret или Supabase service_role key в браузерный код.

## Storage (аватары и вложения)
Создайте buckets `avatars` и `post-images` в Storage. Для публичных изображений можно включить public read; загрузку ограничьте политиками authenticated users. В текущем UI поля вложений обозначены как точка дальнейшей интеграции — готовые bucket names и схема уже предусмотрены, но загрузчик файлов ещё не подключён к формам.

Пример Storage policy (выполнить после создания bucket):
```sql
create policy "authenticated upload post images" on storage.objects
for insert to authenticated with check (bucket_id = 'post-images' and auth.uid()::text = (storage.foldername(name))[1]);
create policy "public read post images" on storage.objects
for select using (bucket_id = 'post-images');
```

## Новости и статьи
Встроенные карточки в `src/App.tsx` — редакционные примеры, не live feed и не должны выдаваться за реальные новости. Таблица `editorial` готова для настоящего контента. Для RSS/API используйте серверную Edge Function или отдельный backend-прокси: не храните секреты RSS/API в клиентском приложении.

## Роли и администрирование
`profiles.role` принимает `user`, `moderator`, `admin`; серверные RLS-политики используют `is_staff()`/`is_admin()`. Первый admin назначается вручную SQL-командой в конце `schema.sql`. Полноценный интерфейс управления пользователями и редакционный CRUD ещё нужно добавить; не выдавайте скрытие кнопок на клиенте за контроль доступа.

## Известные ограничения текущего starter
Это рабочая основа, а не полностью готовый публичный production-сервис. Перед запуском для пользователей необходимо:
- подключить Storage upload UI и проверку типа/размера файлов;
- добавить серверные триггеры для автоматических уведомлений о лайках/ответах/сообщениях;
- реализовать редактирование/удаление комментариев и тем в интерфейсе (RLS для тем уже есть);
- добавить полноценную админ-панель с Edge Functions для блокировок и модерации;
- сделать unread/read UX в сообщениях, вложения, пагинацию и глобальный поиск по нескольким таблицам;
- подключить RSS/API и редактор материалов;
- настроить SMTP, OAuth, домен, резервное копирование, rate limits и мониторинг.
Проверьте политики RLS под свою модель угроз перед production.

## Структура
```
src/
  App.tsx          # страницы, UI и базовые пользовательские сценарии
  main.tsx         # точка входа
  supabase.ts      # клиент Supabase
  style.css        # дизайн и адаптивность
supabase/
  schema.sql       # PostgreSQL, роли, индексы, RLS, Realtime
.env.example
```
