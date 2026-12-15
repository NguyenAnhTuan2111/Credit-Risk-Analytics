# PAY status và chuyển dịch theo tháng

Nguồn: `dbo.fact_monthly_credit_card`, sáu kỳ 04–09/2005. Mã `raw_repayment_status` được giữ nguyên; không dùng target default. Đây là phân tích mô tả mã trạng thái trong dataset, không phải hệ thống phân loại DPD của ngân hàng. Trang [UCI](https://archive.ics.uci.edu/dataset/350/defaultofcreditcardclients) mô tả -1 là thanh toán đúng hạn và các mã dương 1–9 là mức độ chậm thanh toán; trang không định nghĩa 0 hoặc -2. Cần xác minh thêm nguồn gốc, quy tắc ghi nhận và cách mã được tạo trước khi dùng cho nghiệp vụ. Không quy đổi -2, -1 hoặc 0 thành DPD, không xem một lần mã dương là một lần default.

| View | Grain | Định nghĩa |
|---|---|---|
| `vw_pay_status_monthly_distribution` | tháng, mã PAY gốc | Số khách hàng và tỷ lệ trên toàn bộ customer-month của tháng. Chỉ xuất hiện các mã có quan sát. |
| `vw_pay_positive_monthly` | tháng | Số và tỷ lệ customer-month có PAY > 0; mẫu số là số customer-month của tháng. |
| `vw_customer_pay_summary` | khách hàng có lịch sử | Số kỳ quan sát, số tháng PAY dương, chuỗi dài nhất PAY dương liên tiếp, mã PAY lớn nhất và mã dương lớn nhất. `maximum_positive_pay_code` NULL nếu không có mã dương; mã lớn nhất là cực đại quan sát, không phải DPD chính thức hay kết luận mức độ rủi ro. |
| `vw_pay_transitions` | khách hàng, cặp tháng liên tiếp | `LAG` lấy kỳ trước; chỉ xuất chuyển dịch khi hai kỳ liền nhau theo lịch. Giữ từng mã gốc. `positive_code_change` so sánh số học tăng/giảm/không đổi chỉ khi cả hai mã dương; các cặp khác là không so sánh. Không gọi giảm là chữa khỏi. |
| `vw_pay_transition_matrix` | cặp tháng, mã nguồn, mã đích | Số khách hàng của ô chia cho tổng khách hàng có mã nguồn trong cùng cặp tháng. Mẫu số dương với mọi ô quan sát, `NULLIF` bảo vệ phép chia. Không có dòng cho ô không quan sát; cần tự tạo tập mã và điền 0 nếu trình bày ma trận đầy đủ. Không cộng tỷ lệ qua nhiều nhóm nguồn. |
| `vw_positive_pay_transition_summary` | cặp tháng | Conditional aggregation số chuyển dịch giữa hai mã dương tăng, giảm, không đổi; phần còn lại `not_comparable`. Mỗi khách hàng xuất hiện tối đa một lần cho mỗi cặp. |

Chuỗi dương phải gồm các tháng liền nhau theo lịch; tháng không quan sát ngắt chuỗi, mã không dương cũng ngắt chuỗi. Kết quả chỉ là chuỗi dài nhất trong cửa sổ dữ liệu, không biết trạng thái trước/sau sáu tháng. Nếu có thiếu kỳ, `vw_pay_transitions` không tạo chuyển dịch bắc qua khoảng trống; số lần chuyển dịch vì vậy có thể dưới 5. Một mã PAY cao hơn chỉ là so sánh mã trong dữ liệu nguồn; không khẳng định tương đương bucket DPD hay thay đổi rủi ro của ngân hàng.

Các tỷ lệ là số thập phân dạng phần, không phải phần trăm. Validation kiểm tra toàn bộ transition bằng self-join theo tháng trước độc lập với `LAG`; chuỗi liên tiếp được đối chiếu độc lập bằng liệt kê khoảng tháng cho 100 khách hàng đầu tiên. Xem `reports/validation_summary.md`.
