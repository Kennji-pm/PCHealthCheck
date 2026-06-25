# PC Health Check - All in One

Công cụ kiểm tra toàn diện sức khỏe PC/Laptop, dùng khi mua máy cũ.
Chỉ cần bấm 1 nút, script tự phát hiện cấu hình máy, kiểm tra mọi khía cạnh và chấm điểm.

## Cách dùng

1. Giải nén/copy **2 file** này ra **cùng một thư mục** (bắt buộc để cùng chỗ):
   - `Start_Check.bat`
   - `PC_Health_Check.ps1`
2. Double-click vào `Start_Check.bat`.
3. Sẽ có popup UAC xin quyền Administrator → bấm **Yes** (bắt buộc phải đồng ý, nếu không sẽ thiếu nhiều mục kiểm tra chuyên sâu như SMART, Battery report, Event Log...).
4. Script tự động chạy lần lượt qua các mục kiểm tra tự động (không cần làm gì, chỉ cần ngồi xem console chạy).
5. Sau phần tự động, script sẽ hỏi bạn 2 việc:
   - Có muốn chạy **Stress Test CPU 15 giây** không (kiểm tra tụt xung/quá nhiệt khi tải nặng — quạt sẽ chạy to tạm thời, hoàn toàn an toàn, chỉ là tải phần mềm).
   - Các bài **test thủ công**: bàn phím, màn hình (dead pixel), loa, mic, webcam — script sẽ mở từng công cụ và hỏi bạn xác nhận Y/N.
6. Cuối cùng, script tự tạo 1 file báo cáo HTML đẹp, có chấm điểm tổng, lưu ra Desktop và tự mở lên cho bạn xem.

Toàn bộ quá trình mất khoảng 3-7 phút (tùy bạn có làm các bài test thủ công hay không).

## Script kiểm tra những gì

| Nhóm | Nội dung |
|---|---|
| Hệ thống | Hãng/Model, Serial Number, BIOS, Mainboard — để đối chiếu với tem dán dưới máy |
| OS & License | Phiên bản Windows, trạng thái kích hoạt (phát hiện Windows lậu/crack), OEM key gắn trong BIOS |
| CPU | Tên, nhân/luồng, xung nhịp, tải hiện tại, **stress test throttling tùy chọn** |
| RAM | Dung lượng, từng khe, tốc độ rated vs tốc độ đang chạy, single/dual channel |
| Ổ cứng/SSD | SMART health, độ hao mòn (wear), dung lượng trống, **test tốc độ đọc/ghi thực tế** (phát hiện ổ fake dung lượng) |
| GPU | Tên card, VRAM, driver, độ phân giải/tần số quét hiện tại |
| Pin | **% độ chai pin** (Design Capacity vs Full Charge Capacity từ `powercfg /batteryreport`), cycle count nếu có |
| Nhiệt độ | Đọc qua WMI nếu máy hỗ trợ (nhiều laptop OEM không hỗ trợ — script sẽ khuyến nghị dùng HWiNFO64) |
| Màn hình | Số màn hình, độ phân giải, tần số quét, **test dead pixel/sọc màn hình full-screen** |
| Âm thanh | Danh sách thiết bị audio, **test loa, test mic (qua Settings), test webcam** |
| Mạng | Adapter (LAN/WiFi), tín hiệu WiFi, test ping Internet, Bluetooth |
| Bảo mật | Windows Defender, Firewall, TPM, Secure Boot, **cảnh báo BitLocker khóa ổ (rất quan trọng khi mua máy cũ)** |
| Độ ổn định | Lịch sử lỗi/crash hệ thống 30 ngày qua, số lần BSOD, tuổi bản cài Windows |
| USB/Peripherals | USB controller, thiết bị USB đang cắm, webcam |

## Cách chấm điểm

Mỗi mục đo được sẽ có điểm và điểm tối đa riêng (ví dụ Pin nặng 15 điểm vì rất quan trọng với máy cũ, OS license 7 điểm...). Điểm tổng = tổng điểm đạt được / tổng điểm tối đa, ra phần trăm và xếp hạng A/B/C/D/F. Các mục thông tin thuần (model, serial, tên CPU...) không tính điểm, chỉ hiển thị để bạn đối chiếu thủ công.

## Lưu ý quan trọng khi mua máy cũ (script không tự làm được)

- **Đối chiếu Serial Number** trong báo cáo với tem dán dưới đáy máy và với hóa đơn/listing của người bán.
- **Mở vỏ máy quan sát** ốc có dấu hiệu đã mở (trầy, tróc sơn vít) hay tem bảo hành còn nguyên không.
- Nếu báo cáo cho thấy **BitLocker đang khóa ổ hệ thống**, bắt buộc phải xin Recovery Key từ người bán trước khi thanh toán, nếu không sẽ không cài lại được Windows.
- Nhiệt độ đọc qua WMI **không phải lúc nào cũng chính xác/đầy đủ** trên mọi laptop — nếu nghi ngờ máy nóng, nên cài thêm **HWiNFO64** (miễn phí) để xem trực tiếp nhiệt độ CPU/GPU/SSD khi chạy game/benchmark thật.
- Tốc độ đọc/ghi ổ đĩa trong script là **ước lượng nhanh** (test 200MB) — nếu nghi ngờ ổ bị fake dung lượng nặng, dùng thêm **CrystalDiskInfo** hoặc **H2testw** để kiểm tra triệt để.

## Yêu cầu

- Windows 10 hoặc Windows 11.
- PowerShell 5.1 (có sẵn mặc định trên Windows, không cần cài thêm gì).
- Quyền Administrator (script tự xin qua UAC, không cần chỉnh execution policy thủ công vì `.bat` đã gọi kèm `-ExecutionPolicy Bypass`).
- Không cần kết nối Internet (trừ mục test ping mạng — nếu không có mạng, mục đó sẽ chỉ báo WARN, không ảnh hưởng các mục khác).

## Một vài ghi chú kỹ thuật

- Toàn bộ chữ trong script được viết không dấu (tiếng Việt không dấu) để đảm bảo chạy đúng trên **mọi codepage console Windows**, tránh lỗi hiển thị ô vuông/ký tự lạ khi mang sang máy khác.
- Báo cáo HTML cuối cùng vẫn hiển thị đầy đủ, có màu sắc (PASS xanh / WARN vàng / FAIL đỏ / INFO xanh dương), lưu tại Desktop với tên dạng `PC_Health_Report_<ngày>_<giờ>.html`.
- Nếu muốn chạy lại nhiều lần (ví dụ trước/sau khi thương lượng giá), chỉ cần bấm `Start_Check.bat` lại — mỗi lần sẽ tạo 1 file báo cáo mới, không đè lên báo cáo cũ.
