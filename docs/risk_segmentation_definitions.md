# Risk monitoring và EWI — quy tắc thử nghiệm

Quy tắc dưới đây được xác định trước khi đánh giá outcome, áp dụng trên lịch sử 04–09/2005. Đây là mức ưu tiên theo dõi minh họa, không phải chính sách TPBank, credit score hay dự báo xác suất default. Không sử dụng giới tính, tuổi, học vấn, hôn nhân hoặc outcome để xây dựng feature, cờ hoặc nhóm.

## Features

Grain một khách hàng, gốc từ dimension khách hàng. `credit_limit`, `latest_pay_code`, `latest_bill_amount`, `latest_payment_amount` lấy tại 09/2005; hạn mức là snapshot lặp lại của nguồn. `positive_pay_months` đếm các tháng PAY > 0; `longest_positive_streak` là chuỗi dương dài nhất theo các tháng liên tiếp; `maximum_positive_pay_code` là mã dương lớn nhất, NULL nếu không có mã dương. Các feature lịch sử chỉ tính trong 04–09/2005.

`latest_bill_to_limit_ratio` là bill/limit tháng 9; `average_bill_to_limit_ratio` là trung bình đơn giản các ratio tháng có limit dương; `bill_to_limit_change_april_to_september` là ratio tháng 9 trừ tháng 4. Không tính khi mẫu số không dương hoặc dữ liệu cần thiết thiếu. Đây là proxy, không phải utilization đã xác minh. `recent_positive_pay_entry_flag` là PAY tháng 8 <= 0 và tháng 9 > 0; `recent_positive_code_increase_flag` là cả hai mã dương và mã tháng 9 lớn hơn tháng 8; `recent_zero_payment_flag` là payment tháng 9 bằng 0 và bill dương. Flag NULL nếu thiếu đầu vào.

## Cờ EWI

- `persistent_positive_pay`: ít nhất 3 tháng PAY dương; `consecutive_positive_pay`: chuỗi dương dài nhất ít nhất 2 tháng.
- `elevated_latest_pay`: PAY tháng 9 >= 2.
- `high_bill_to_limit`: ratio tháng 9 > 0,90; `above_limit_bill`: > 1,00.
- `recent_positive_pay_entry`, `recent_positive_code_increase`, `zero_payment_positive_bill`: tương ứng ba feature flag ở trên.

So sánh các ngưỡng ratio bằng phép nhân số nguyên chính xác; không làm tròn ratio trước khi phân loại. Riêng 0 payment không đủ chứng minh chậm thanh toán. Các flag có thể chồng lấn; NULL nghĩa là không đánh giá được, không tính vào nhóm không được gắn cờ.

## Thứ tự segment cố định

1. **Unknown/Insufficient Data**: thiếu bất kỳ tháng nào trong sáu kỳ, thiếu thông tin đầu kỳ/cuối kỳ hoặc không tính được ratio của bất kỳ tháng nào trong sáu kỳ (bao gồm limit không dương). Không coi dữ liệu thiếu là không có cảnh báo.
2. **High Monitoring Priority**: PAY tháng 9 >= 2 **hoặc** ít nhất 3 tháng PAY dương. Lý do hiển thị theo thứ tự latest PAY, sau đó persistent.
3. **Medium Monitoring Priority**: chưa thuộc High nhưng có chuỗi PAY dương >= 2, hoặc recent entry, recent positive code increase, high bill-to-limit, hoặc zero payment with positive bill. Lý do theo thứ tự vừa nêu.
4. **Low Monitoring Priority**: đủ dữ liệu và không thỏa các điều kiện trên.

Đây là quy tắc ưu tiên loại trừ, không cộng điểm các cờ lồng nhau; Above-Limit là tập con của High Bill-to-Limit, không tạo thêm điểm. Mỗi khách hàng chỉ có một segment và một lý do ưu tiên đầu tiên.

## Đánh giá và giới hạn

Sau khi segment đã được cố định, mới join outcome một-một theo customer_id. Outcome không có kỳ xác minh độc lập ngoài nhãn nguồn; không join trực tiếp vào fact tháng. `default rate = defaults / khách hàng có outcome`, `lift = rate nhóm / rate toàn bộ`, `capture = defaults được gắn cờ / tổng defaults có outcome`. Flag coverage tính trên khách hàng đánh giá được; số unknown và thiếu outcome được thể hiện riêng. Với flag, rate nhóm flag=0/1 chỉ bao gồm outcome đã biết. Các tập flag chồng lấn, vì vậy không cộng coverage hay capture của chúng. Đây là đánh giá hồi cứu trên cùng dataset, không chứng minh hiệu quả ngoài mẫu hay lợi ích kinh doanh.
