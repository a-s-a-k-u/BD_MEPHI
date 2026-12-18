DROP TABLE IF EXISTS
    Журнал_аудита,
    Решение_по_жалобе,
    Жалоба,
    Запись_на_приём,
    Слот_приёма,
    Оплата_начисления,
    Платеж,
    Начисление,
    Ответ_на_запрос,
    Межвед_запрос,
    Событие_статуса,
    Версия_документа,
    Документ_заявления,
    Заявление,
    Требование_регламента,
    Регламент,
    Услуга,
    Ведомство,
    Пользователь,
    Организация_заявителя
CASCADE;

CREATE TABLE Организация_заявителя (
    id BIGINT PRIMARY KEY,
    Наименование VARCHAR(255) NOT NULL,
    ИНН VARCHAR(12) NOT NULL UNIQUE,
    ОГРН VARCHAR(15) NOT NULL UNIQUE,
    Адрес TEXT NOT NULL,
    Телефон VARCHAR(20) NOT NULL,
    Электронная_почта VARCHAR(255) NOT NULL UNIQUE
);

CREATE TABLE Пользователь (
    id BIGINT PRIMARY KEY,
    Фамилия VARCHAR(100) NOT NULL,
    Имя VARCHAR(100) NOT NULL,
    Отчество VARCHAR(100),
    Электронная_почта VARCHAR(255) NOT NULL UNIQUE,
    Телефон VARCHAR(20) NOT NULL UNIQUE,
    Роль VARCHAR(30) NOT NULL,
    Организация_id BIGINT REFERENCES Организация_заявителя(id) ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE TABLE Ведомство (
    id BIGINT PRIMARY KEY,
    Наименование VARCHAR(255) NOT NULL,
    Код VARCHAR(50) NOT NULL UNIQUE,
    Адрес TEXT NOT NULL,
    Телефон VARCHAR(20) NOT NULL,
    Электронная_почта VARCHAR(255) NOT NULL UNIQUE
);

CREATE TABLE Услуга (
    id BIGINT PRIMARY KEY,
    Наименование VARCHAR(255) NOT NULL,
    Описание TEXT,
    Стоимость NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
    Признак_платности BOOLEAN NOT NULL DEFAULT FALSE,
    Ведомство_id BIGINT NOT NULL REFERENCES Ведомство(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE Регламент (
    id BIGINT PRIMARY KEY,
    Наименование VARCHAR(255) NOT NULL,
    Версия VARCHAR(20) NOT NULL,
    Дата_утверждения DATE NOT NULL,
    Срок_оказания_дней INTEGER NOT NULL CHECK (Срок_оказания_дней > 0),
    Срок_проверки_дней INTEGER NOT NULL DEFAULT 1 CHECK (Срок_проверки_дней BETWEEN 1 AND Срок_оказания_дней),
    Категория_заявителя TEXT NOT NULL DEFAULT 'Все'
        CHECK (Категория_заявителя IN ('Все', 'Гражданин', 'Представитель')),
    Срок_действия DATE,
    Статус VARCHAR(20) NOT NULL,
    Услуга_id BIGINT NOT NULL REFERENCES Услуга(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    UNIQUE (Версия, Услуга_id)
);

CREATE TABLE Требование_регламента (
    id INTEGER NOT NULL,
    Регламент_id BIGINT NOT NULL REFERENCES Регламент(id) ON DELETE CASCADE ON UPDATE CASCADE,
    Наименование VARCHAR(255) NOT NULL,
    Описание TEXT NOT NULL,
    Обязательность BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (id, Регламент_id)
);

CREATE TABLE Заявление (
    id BIGINT PRIMARY KEY,
    Номер VARCHAR(50) NOT NULL UNIQUE,
    Пользователь_id BIGINT NOT NULL REFERENCES Пользователь(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Регламент_id BIGINT NOT NULL REFERENCES Регламент(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Дата_и_время_подачи TIMESTAMPTZ NOT NULL,
    Состав_запроса TEXT NOT NULL,
    Статус VARCHAR(30) NOT NULL
);

CREATE TABLE Документ_заявления (
    id BIGINT NOT NULL,
    PRIMARY KEY (id, Заявление_id),
    Заявление_id BIGINT NOT NULL REFERENCES Заявление(id) ON DELETE CASCADE ON UPDATE CASCADE,
    Дата_выдачи DATE NOT NULL,
    Наименование VARCHAR(255) NOT NULL,
    Тип VARCHAR(50) NOT NULL
);

CREATE TABLE Версия_документа (
    id INTEGER NOT NULL,
    Документ_id BIGINT NOT NULL,
    Заявление_id BIGINT NOT NULL,
    FOREIGN KEY (Документ_id, Заявление_id) REFERENCES Документ_заявления(id, Заявление_id) ON DELETE CASCADE ON UPDATE CASCADE,
    Содержимое TEXT NOT NULL,
    Дата_и_время_создания TIMESTAMPTZ NOT NULL,
    Пользователь_id BIGINT NOT NULL REFERENCES Пользователь(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    PRIMARY KEY (id, Документ_id, Заявление_id)
);

CREATE TABLE Событие_статуса (
    id BIGINT PRIMARY KEY,
    Статус_из VARCHAR(30),
    Статус_в VARCHAR(30) NOT NULL,
    Дата_и_время_события TIMESTAMPTZ NOT NULL,
    Срок_исполнения DATE NOT NULL,
    Заявление_id BIGINT NOT NULL REFERENCES Заявление(id) ON DELETE CASCADE ON UPDATE CASCADE,
    Ведомство_id BIGINT NOT NULL REFERENCES Ведомство(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Пользователь_id BIGINT NOT NULL REFERENCES Пользователь(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE Межвед_запрос (
    id BIGINT PRIMARY KEY,
    Статус VARCHAR(20) NOT NULL,
    Номер VARCHAR(50) NOT NULL UNIQUE,
    Дата_и_время_отправки TIMESTAMPTZ NOT NULL,
    Содержание TEXT NOT NULL,
    Заявление_id BIGINT NOT NULL REFERENCES Заявление(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Инициатор_id BIGINT NOT NULL REFERENCES Пользователь(id),
    Повтор_запроса_id BIGINT REFERENCES Межвед_запрос(id),
    CHECK (Повтор_запроса_id IS NULL OR Повтор_запроса_id <> id),
    Ведомство_инициатор_id BIGINT NOT NULL REFERENCES Ведомство(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Ведомство_получатель_id BIGINT NOT NULL REFERENCES Ведомство(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CHECK (Ведомство_инициатор_id <> Ведомство_получатель_id)
);

CREATE TABLE Ответ_на_запрос (
    id BIGINT PRIMARY KEY,
    Статус VARCHAR(20) NOT NULL,
    Дата_и_время_ответа TIMESTAMPTZ NOT NULL,
    Проверен_в TIMESTAMPTZ,
    CHECK (Проверен_в >= Дата_и_время_ответа),
    CHECK (Статус <> 'принят' OR Проверен_в IS NOT NULL),
    Содержание TEXT NOT NULL,
    Запрос_id BIGINT NOT NULL REFERENCES Межвед_запрос(id) ON DELETE CASCADE ON UPDATE CASCADE,
    Ведомство_id BIGINT NOT NULL REFERENCES Ведомство(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE Начисление (
    id BIGINT PRIMARY KEY,
    Валюта CHAR(3) NOT NULL,
    Основание VARCHAR(255) NOT NULL,
    Сумма NUMERIC(10, 2) NOT NULL CHECK (Сумма > 0),
    Дата_начисления DATE NOT NULL,
    Статус VARCHAR(30) NOT NULL,
    Заявление_id BIGINT NOT NULL REFERENCES Заявление(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Ведомство_id BIGINT NOT NULL REFERENCES Ведомство(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE Платеж (
    id BIGINT PRIMARY KEY,
    Статус VARCHAR(30) NOT NULL,
    Валюта CHAR(3) NOT NULL,
    Сумма NUMERIC(10, 2) NOT NULL CHECK (Сумма > 0),
    Дата_платежа TIMESTAMPTZ NOT NULL,
    Способ_оплаты VARCHAR(30) NOT NULL,
    Пользователь_id BIGINT NOT NULL REFERENCES Пользователь(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE Оплата_начисления (
    Начисление_id BIGINT NOT NULL REFERENCES Начисление(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Платёж_id BIGINT NOT NULL REFERENCES Платеж(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Сумма_оплаты NUMERIC(10, 2) NOT NULL CHECK (Сумма_оплаты > 0),
    Дата_оплаты TIMESTAMPTZ NOT NULL,
    Признак_закрытия BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (Начисление_id, Платёж_id)
);

CREATE TABLE Слот_приёма (
    id BIGINT PRIMARY KEY,
    Дата_приема DATE NOT NULL,
    Время_начала TIME NOT NULL,
    Время_окончания TIME NOT NULL,
    Адрес TEXT NOT NULL,
    Услуга_id BIGINT NOT NULL REFERENCES Услуга(id) ON UPDATE CASCADE,
    Вместимость INTEGER NOT NULL CHECK (Вместимость > 0),
    UNIQUE (Услуга_id, Адрес, Дата_приема, Время_начала),
    UNIQUE (id, Вместимость),
    CHECK (Время_окончания > Время_начала)
);

-- Составной FK не позволяет подставить вместимость больше установленной.
CREATE TABLE Запись_на_приём (
    id BIGINT PRIMARY KEY,
    Слот_id BIGINT NOT NULL,
    Вместимость INTEGER NOT NULL,
    Место INTEGER NOT NULL CHECK (Место BETWEEN 1 AND Вместимость),
    FOREIGN KEY (Слот_id, Вместимость) REFERENCES Слот_приёма(id, Вместимость) ON UPDATE CASCADE,
    UNIQUE (Слот_id, Место),
    Пользователь_id BIGINT NOT NULL REFERENCES Пользователь(id) ON DELETE CASCADE ON UPDATE CASCADE,
    Заявление_id BIGINT NOT NULL UNIQUE REFERENCES Заявление(id) ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE Жалоба (
    id BIGINT PRIMARY KEY,
    Номер VARCHAR(50) NOT NULL UNIQUE,
    Дата_и_время_подачи TIMESTAMPTZ NOT NULL,
    Содержание TEXT NOT NULL,
    Срок_рассмотрения DATE NOT NULL CHECK (Срок_рассмотрения >= Дата_и_время_подачи::date),
    Тип VARCHAR(50) NOT NULL,
    Статус VARCHAR(30) NOT NULL,
    Пользователь_id BIGINT NOT NULL REFERENCES Пользователь(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Ведомство_id BIGINT NOT NULL REFERENCES Ведомство(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Заявление_id BIGINT NOT NULL REFERENCES Заявление(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE Решение_по_жалобе (
    id BIGINT PRIMARY KEY,
    Вид_решения VARCHAR(50) NOT NULL,
    Решение TEXT NOT NULL,
    Дата_и_время_решения TIMESTAMPTZ NOT NULL,
    Пользователь_id BIGINT NOT NULL REFERENCES Пользователь(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    Жалоба_id BIGINT NOT NULL UNIQUE REFERENCES Жалоба(id) ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE Журнал_аудита (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    Пользователь_id BIGINT NOT NULL REFERENCES Пользователь(id),
    Запись_id BIGINT NOT NULL,
    Заявление_id BIGINT REFERENCES Заявление(id) ON DELETE SET NULL ON UPDATE CASCADE,
    Событие_статуса_id BIGINT REFERENCES Событие_статуса(id) ON DELETE SET NULL ON UPDATE CASCADE,
    Запрос_id BIGINT REFERENCES Межвед_запрос(id) ON DELETE SET NULL ON UPDATE CASCADE,
    Дата_и_время_события TIMESTAMPTZ NOT NULL,
    Тип_действия VARCHAR(50) NOT NULL,
    Тип_сущности VARCHAR(50) NOT NULL,
    Старое_значение TEXT,
    Новое_значение TEXT
);

-- У события и решения автор указан в Пользователь_id, у запроса в Инициатор_id.
CREATE OR REPLACE FUNCTION записать_аудит() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    номер_заявления bigint;
    номер_события bigint;
    номер_запроса bigint;
BEGIN
    IF TG_TABLE_NAME = 'Решение_по_жалобе' THEN
        SELECT Заявление_id INTO номер_заявления FROM Жалоба WHERE id=NEW.Жалоба_id;
    ELSE
        номер_заявления := NEW.Заявление_id;
        IF TG_TABLE_NAME = 'Событие_статуса' THEN
            номер_события := NEW.id;
        ELSE
            номер_запроса := NEW.id;
        END IF;
    END IF;
    INSERT INTO Журнал_аудита (Пользователь_id, Запись_id, Дата_и_время_события,
        Тип_действия, Тип_сущности, Старое_значение, Новое_значение,
        Заявление_id, Событие_статуса_id, Запрос_id)
    VALUES ((to_jsonb(NEW)->>TG_ARGV[0])::bigint, NEW.id, statement_timestamp(),
            TG_OP, TG_TABLE_NAME, CASE WHEN TG_OP='UPDATE' THEN to_jsonb(OLD)::text END,
            to_jsonb(NEW)::text, номер_заявления, номер_события, номер_запроса);
    RETURN NULL;
END;
$$;

CREATE TRIGGER аудит_истории AFTER INSERT OR UPDATE ON Событие_статуса
FOR EACH ROW EXECUTE FUNCTION записать_аудит('Пользователь_id');
CREATE TRIGGER аудит_решения AFTER INSERT OR UPDATE ON Решение_по_жалобе
FOR EACH ROW EXECUTE FUNCTION записать_аудит('Пользователь_id');
CREATE TRIGGER аудит_запросов AFTER INSERT OR UPDATE ON Межвед_запрос
FOR EACH ROW EXECUTE FUNCTION записать_аудит('Инициатор_id');
