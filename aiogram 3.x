import asyncio
import logging
import sqlite3
from aiogram import Bot, Dispatcher, F, types
from aiogram.filters import CommandStart, Command
from aiogram.fsm.context import FSMContext
from aiogram.fsm.state import State, StatesGroup
from aiogram.types import ReplyKeyboardMarkup, KeyboardButton, InlineKeyboardMarkup, InlineKeyboardButton

# ================= SOZLAMALAR =================
BOT_TOKEN = "SIZNING_BOT_TOKENINGIZ"  # @BotFather dan olingan token
ADMIN_ID = 123456789  # O'zingizning Telegram ID raqamingiz (@userinfobot dan oling)
# ==============================================

logging.basicConfig(level=logging.INFO)
bot = Bot(token=BOT_TOKEN)
dp = Dispatcher()

# Ma'lumotlar bazasini sozlash (SQLite)
conn = sqlite3.connect("books.db")
cursor = conn.cursor()
cursor.execute("""
CREATE TABLE IF NOT EXISTS books (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    author TEXT NOT NULL,
    file_id TEXT NOT NULL
)
""")
conn.commit()


# Holatlar (FSM) - Admin kitob qo'shishi uchun
class AddBookState(StatesGroup):
    title = State()
    author = State()
    file = State()


# Asosiy menyu tugmalari
def main_menu(user_id: int):
    buttons = [
        [KeyboardButton(text="🔍 Kitob qidirish"), KeyboardButton(text="📚 Barcha kitoblar")]
    ]
    if user_id == ADMIN_ID:
        buttons.append([KeyboardButton(text="➕ Kitob qo'shish (Admin)")])
    return ReplyKeyboardMarkup(keyboard=buttons, resize_keyboard=True)


# /start buyrug'i
@dp.message(CommandStart())
async def cmd_start(message: types.Message):
    await message.answer(
        f"Assalomu alaykum, {message.from_user.full_name}! 📚\n\n"
        "Elektron kutubxona botiga xush kelibsiz.\n"
        "Kitob topish uchun uning nomini yoki muallifini yozib yuboring.",
        reply_markup=main_menu(message.from_user.id)
    )


# --- ADMIN: KITOB QO'SHISH ---
@dp.message(F.text == "➕ Kitob qo'shish (Admin)")
async def start_add_book(message: types.Message, state: FSMContext):
    if message.from_user.id != ADMIN_ID:
        return
    await message.answer("📖 Kitob nomini kiriting:")
    await state.set_state(AddBookState.title)


@dp.message(AddBookState.title)
async def process_title(message: types.Message, state: FSMContext):
    await state.update_data(title=message.text)
    await message.answer("✍️ Kitob muallifini kiriting:")
    await state.set_state(AddBookState.author)


@dp.message(AddBookState.author)
async def process_author(message: types.Message, state: FSMContext):
    await state.update_data(author=message.text)
    await message.answer("📎 Endi kitob faylini (PDF, EPUB, DOC) yuboring:")
    await state.set_state(AddBookState.file)


@dp.message(AddBookState.file, F.document)
async def process_file(message: types.Message, state: FSMContext):
    data = await state.get_data()
    file_id = message.document.file_id

    cursor.execute(
        "INSERT INTO books (title, author, file_id) VALUES (?, ?, ?)",
        (data["title"], data["author"], file_id)
    )
    conn.commit()

    await message.answer(
        f"✅ <b>{data['title']}</b> ({data['author']}) bazaga muvaffaqiyatli qo'shildi!",
        parse_mode="HTML",
        reply_markup=main_menu(message.from_user.id)
    )
    await state.clear()


# --- BARCHA KITOBLAR RO'YXATI ---
@dp.message(F.text == "📚 Barcha kitoblar")
async def list_all_books(message: types.Message):
    cursor.execute("SELECT id, title, author FROM books ORDER BY id DESC LIMIT 20")
    books = cursor.fetchall()

    if not books:
        await message.answer("Hozircha bazada kitoblar yo'q.")
        return

    keyboard = InlineKeyboardMarkup(inline_keyboard=[
        [InlineKeyboardButton(text=f"📖 {title} — {author}", callback_data=f"book_{book_id}")]
        for book_id, title, author in books
    ])
    await message.answer("So'nggi qo'shilgan kitoblar:", reply_markup=keyboard)


# --- KITOB QIDIRISH ---
@dp.message(F.text == "🔍 Kitob qidirish")
async def search_prompt(message: types.Message):
    await message.answer("🔎 Qidirayotgan kitobingiz nomi yoki muallifini yozing:")


@dp.message(F.text)
async def search_books(message: types.Message):
    query = f"%{message.text.strip()}%"
    cursor.execute(
        "SELECT id, title, author FROM books WHERE title LIKE ? OR author LIKE ? LIMIT 15",
        (query, query)
    )
    results = cursor.fetchall()

    if not results:
        await message.answer("❌ Afsuski, bunday kitob topilmadi.")
        return

    keyboard = InlineKeyboardMarkup(inline_keyboard=[
        [InlineKeyboardButton(text=f"📥 {title} — {author}", callback_data=f"book_{book_id}")]
        for book_id, title, author in results
    ])
    await message.answer(f"🔎 <b>«{message.text}»</b> bo'yicha topilgan natijalar:", parse_mode="HTML", reply_markup=keyboard)


# --- TANLANGAN KITOBNI YUBORISH ---
@dp.callback_query(F.data.startswith("book_"))
async def send_book(callback: types.CallbackQuery):
    book_id = int(callback.data.split("_")[1])
    cursor.execute("SELECT title, author, file_id FROM books WHERE id = ?", (book_id,))
    book = cursor.fetchone()

    if book:
        title, author, file_id = book
        await callback.message.answer_document(
            document=file_id,
            caption=f"📖 <b>{title}</b>\n✍️ Muallif: {author}",
            parse_mode="HTML"
        )
    else:
        await callback.answer("Kitob topilmadi!", show_alert=True)
    await callback.answer()


async def main():
    await dp.start_polling(bot)


if __name__ == "__main__":
    asyncio.run(main())
