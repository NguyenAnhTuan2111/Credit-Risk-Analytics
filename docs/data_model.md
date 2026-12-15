# Mô hình dữ liệu và quyết định chuyển đổi

Nguồn: [UCI Default of Credit Card Clients](https://archive.ics.uci.edu/dataset/350/defaultofcreditcardclients), Yeh (2009), CC BY 4.0. Tên CSV và cột dùng snake_case. Số nguyên được đọc thành int64; tháng dùng chuỗi ngày ISO `YYYY-MM-DD` là ngày đầu tháng, cần import thành DATE. Số tiền theo TWD; sử dụng BIGINT khi lưu SQL. Các tệp CSV không tự áp đặt ràng buộc PK/FK.

| Bảng | Grain | PK | FK / nội dung |
|---|---|---|---|
| dim_customer | Một khách hàng trong snapshot nguồn | customer_id | Mã giới tính, học vấn, hôn nhân gốc; nhóm tương ứng; tuổi tại thời điểm dữ liệu nguồn |
| dim_month | Một tháng lịch sử | reporting_month | Sáu tháng 04–09/2005 |
| fact_monthly_credit_card | Một khách hàng và một tháng lịch sử | (customer_id, reporting_month) | customer_id → dim_customer; reporting_month → dim_month; credit_limit, bill_amount, payment_amount, raw_repayment_status |
| fact_payment_outcome | Một khách hàng, một nhãn outcome của dataset | customer_id | customer_id → dim_customer; default_next_month |

Quan hệ lọc một chiều từ dimension sang fact. DimCustomer 1:N FactMonthlyCreditCard và 1:1 FactPaymentOutcome; DimMonth 1:N FactMonthlyCreditCard. Hai fact không nối trực tiếp. FactPaymentOutcome không có month key: chưa xác minh ngày outcome cụ thể, vì vậy không gán outcome vào từng tháng hoặc tạo xu hướng default theo tháng. Bộ lọc tháng không tự lọc outcome. Không cộng outcome sau khi join trực tiếp sang sáu dòng tháng; tính số default từ fact outcome ở grain khách hàng. Nếu cần lọc theo lịch sử tháng, xác định tập customer ID duy nhất trước khi tính. Credit limit là snapshot nguồn lặp lại cho mỗi tháng, không có bằng chứng hạn mức thực tế từng tháng; không cộng qua thời gian.

## Ánh xạ kỳ

Theo phần mô tả biến UCI, các kỳ từ tháng 09 về tháng 04 năm 2005:

| reporting_month | Repayment status | Bill | Payment |
|---|---|---|---|
| 2005-09-01 | PAY_0 | BILL_AMT1 | PAY_AMT1 |
| 2005-08-01 | PAY_2 | BILL_AMT2 | PAY_AMT2 |
| 2005-07-01 | PAY_3 | BILL_AMT3 | PAY_AMT3 |
| 2005-06-01 | PAY_4 | BILL_AMT4 | PAY_AMT4 |
| 2005-05-01 | PAY_5 | BILL_AMT5 | PAY_AMT5 |
| 2005-04-01 | PAY_6 | BILL_AMT6 | PAY_AMT6 |

Tháng là nhãn kỳ theo UCI, không xác định ngày giao dịch hay ngày phát sinh thực tế của từng khoản thanh toán.

## Cleaning và các điểm chờ xác minh

- Bảo toàn tất cả khách hàng; mã nhân khẩu học gốc được lưu để truy vết. Mã EDUCATION 1–3 và MARRIAGE 1–2 được gán nhãn theo UCI; mã 4 của EDUCATION và 3 của MARRIAGE là “others” theo UCI và cùng nhóm `Other/Unknown` với mã ngoài tài liệu. SEX ngoài 1–2 cũng thuộc `Other/Unknown`.
- Không thay thế, cắt hoặc loại bỏ bill âm/0; không diễn giải mã repayment status. Không biến -2, -1, 0 thành số tháng quá hạn.
- Bảo toàn target nhị phân và số tiền; không suy diễn kỳ của target hoặc thời điểm snapshot của hạn mức và thuộc tính khách hàng.
- Tệp đầu vào phải có cột bắt buộc, ID duy nhất, không thiếu và giá trị nguyên; script dừng khi không thỏa, không tự xử lý hoặc loại dòng.
- Kết quả kiểm tra và tổng đối chiếu tại `reports/validation_summary.md`. Trước khi dùng, cần xác minh ý nghĩa các mã ngoài tài liệu, bill âm và kỳ outcome với nguồn/đơn vị nghiệp vụ.
