# ឯកសារ: stable_translator_bot.py (ប្រើ googletrans សម្រាប់បកប្រែ)

from telegram import Update
from telegram.ext import Application, MessageHandler, filters, ContextTypes, CommandHandler
from PIL import Image
import pytesseract
from googletrans import Translator  # ប្រើ googletrans
from io import BytesIO
import os

# --- ការកំណត់សំខាន់ៗ (CONFIGURATION) ---

# !!! ត្រូវជំនួស 'YOUR_TELEGRAM_BOT_TOKEN' ដោយ Bot Token ពិតប្រាកដរបស់អ្នក !!!
TELEGRAM_BOT_TOKEN = "YOUR_TELEGRAM_BOT_TOKEN" 

# កំណត់ភាសាគោលដៅសម្រាប់ការបកប្រែ (Khmer Code: km)
TARGET_LANGUAGE = "km" 

# កំណត់ Tesseract Language Packs (English + Chinese Simplified + Korean)
TESSERACT_LANG = 'eng+chi_sim+kor'

# បង្កើត Instance សម្រាប់បកប្រែ
translator = Translator()


# --- Functions ដំណើរការ Bot ---

def detect_text_ocr(image_content: bytes) -> str | None:
    """ប្រើ Tesseract OCR ដើម្បីទាញយកអត្ថបទពីក្នុងរូបភាព"""
    try:
        # Pytesseract គួរតែដំណើរការដោយផ្ទាល់បន្ទាប់ពី System Install ត្រឹមត្រូវ
        image = Image.open(BytesIO(image_content))
        text = pytesseract.image_to_string(image, lang=TESSERACT_LANG)
        return text.strip()
    except Exception as e:
        print(f"Tesseract OCR Error: {e}")
        # នេះជាកំហុសដែលនៅសល់ពីមុន ត្រូវដោះស្រាយនៅផ្នែកដំឡើង System
        return None

def translate_text(text: str, target_lang: str = TARGET_LANGUAGE) -> str:
    """បកប្រែអត្ថបទដោយប្រើ googletrans Library"""
    try:
        # ប្រើ googletrans.Translator
        translation = translator.translate(text, dest=target_lang)
        return translation.text
    except Exception as e:
        # កំហុស 404 ចាស់នឹងត្រូវបានដោះស្រាយដោយ googletrans ថ្មី
        print(f"Googletrans error: {e}")
        return "❌ ការបកប្រែបរាជ័យ។ (Googletrans Error) សូមសាកល្បងផ្ញើម្ដងទៀតបន្ទាប់ពីពីរបីនាទី។"

# --- Telegram Handlers (មិនមានការផ្លាស់ប្តូរ) ---

async def start_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Commands /start"""
    await update.message.reply_text(
        "🤖 **សូមស្វាគមន៍មកកាន់ Bot បកប្រែរូបភាពឥតគិតថ្លៃ!**\n\n"
        "📨 សូមផ្ញើរូបភាព Manga ដែលអ្នកចង់បកប្រែជាភាសាខ្មែរមកខ្ញុំ!",
        parse_mode='Markdown'
    )

async def handle_photo(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """ទទួលយករូបភាពពីអ្នកប្រើប្រាស់ និងដំណើរការបកប្រែ"""
    
    message = await update.message.reply_text("🔎 **ជំហានទី១៖** កំពុងដំណើរការ OCR...")

    try:
        photo_file = await update.message.photo[-1].get_file()
        photo_stream = BytesIO()
        await photo_file.download_to_memory(photo_stream)
        image_content = photo_stream.getvalue()
        
        original_text = detect_text_ocr(image_content)

        if original_text and len(original_text) > 5:
            
            await context.bot.edit_message_text(
                chat_id=update.effective_chat.id,
                message_id=message.message_id,
                text="🗣️ **ជំហានទី២៖** រកឃើញអត្ថបទហើយ! កំពុងបកប្រែជាភាសាខ្មែរ..."
            )
            
            translated_text = await translate_text(original_text)
            
            final_response = (
                "✅ **ការបកប្រែបានជោគជ័យ!**\n\n"
                "--- **អត្ថបទដើមដែលបានទាញយក (OCR)** ---\n"
                f"```\n{original_text[:1000]}{'...' if len(original_text) > 1000 else ''}\n```\n"
                "----------------------------------------------------\n\n"
                "--- **ភាសាខ្មែរ (Khmer Translation)** ---\n"
                f"{translated_text}"
            )
            
            await context.bot.edit_message_text(
                chat_id=update.effective_chat.id,
                message_id=message.message_id,
                text=final_response,
                parse_mode='Markdown'
            )

        else:
            await context.bot.edit_message_text(
                chat_id=update.effective_chat.id,
                message_id=message.message_id,
                text="❌ **បរាជ័យ៖** មិនអាចរកឃើញអត្ថបទច្បាស់លាស់នៅក្នុងរូបភាពនេះទេ។"
            )

    except Exception as e:
        print(f"An unexpected error occurred: {e}")
        await context.bot.edit_message_text(
            chat_id=update.effective_chat.id,
            message_id=message.message_id,
            text=f"🚨 **កំហុសធ្ងន់ធ្ងរ៖** កើតមានបញ្ហាមួយពេលកំពុងដំណើរការ។"
        )


# --- កម្មវិធីដើម (MAIN APPLICATION) ---

def main():
    """ចាប់ផ្តើម Bot"""
    
    if TELEGRAM_BOT_TOKEN == "YOUR_TELEGRAM_BOT_TOKEN":
        print("🚨 ERROR: សូមជំនួស 'YOUR_TELEGRAM_BOT_TOKEN' នៅក្នុងកូដ!")
        return

    application = Application.builder().token(TELEGRAM_BOT_TOKEN).build()

    application.add_handler(CommandHandler("start", start_command))
    application.add_handler(MessageHandler(filters.PHOTO, handle_photo))
    
    print("🤖 Bot ដំណើរការហើយ... (Press Ctrl+C to stop)")
    application.run_polling(poll_interval=3)

if __name__ == '__main__':
    main()
