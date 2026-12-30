/// Ngôn ngữ của các thông báo lỗi. Ứng dụng đặt lại theo ngôn ngữ đang hiển thị.
bool messagesInEnglish = false;

String tr(String vi, String en) => messagesInEnglish ? en : vi;
