#!/usr/bin/env bash
# Ngân sách RAM/CPU cho từng container, tính theo cấu hình máy chủ.
#
# Dùng chung ở hai nơi nên phải nằm riêng một file: lúc ĐÓNG GÓI (chốt sẵn theo máy
# đích khi biết trước cấu hình khách) và lúc CÀI ĐẶT (tự dò máy thật). Hai bản sao
# của cùng một bảng số chắc chắn sẽ lệch nhau sau vài lần sửa.
#
#   source scripts/resource-profile.sh
#   print_resource_budget <ram_mb> <cores>   # in ra từng dòng KEY=VALUE

# RAM: tổng luôn chừa ≥ 2GB cho hệ điều hành và tiến trình backup. Đặt quá thấp còn tệ
# hơn không đặt — container bị OOM-kill sẽ khởi động lại vô hạn vì `restart: always`.
#
# REDIS_PUBSUB_HARD/SOFT: trần buffer Redis giữ cho MỖI subscriber (ở đây là Centrifugo).
# Buffer này KHÔNG tính vào REDIS_MAXMEMORY, nên nó là phần bộ nhớ duy nhất của Redis
# vượt được mem_limit — mặc định 32mb của Redis bằng nửa MEM_REDIS ở hồ sơ 2GB. Giữ ở
# mức ~1/16 MEM_REDIS: đủ cho burst publish bình thường, chạm trần thì Centrifugo bị
# ngắt và kết nối lại (mất recovery một nhịp) thay vì cả Redis bị OOM-kill.
print_memory_budget() {
    local ram_mb="$1"

    if [ "${ram_mb}" -ge 30000 ]; then
        echo "RESOURCE_PROFILE=32GB"
        echo "MEM_BACKEND=8g";    echo "MEM_POSTGRES=8g";  echo "MEM_LIVEKIT=6g"
        echo "MEM_MINIO=2g";      echo "MEM_CENTRIFUGO=2g"; echo "MEM_REDIS=1g"
        echo "MEM_NGINX=512m";    echo "REDIS_MAXMEMORY=768mb"
        echo "REDIS_PUBSUB_HARD=64mb"; echo "REDIS_PUBSUB_SOFT=16mb"
        echo "PG_SHARED_BUFFERS=2GB";  echo "PG_EFFECTIVE_CACHE_SIZE=6GB"
        echo "PG_WORK_MEM=16MB";       echo "PG_MAINTENANCE_WORK_MEM=512MB"
        echo "PG_AUTOVACUUM_MAX_WORKERS=5"; echo "PG_AUTOVACUUM_COST_LIMIT=3000"
        echo "PG_GIN_PENDING_LIST_LIMIT=4MB"
    elif [ "${ram_mb}" -ge 16000 ]; then
        echo "RESOURCE_PROFILE=16GB"
        echo "MEM_BACKEND=4g";    echo "MEM_POSTGRES=4g";  echo "MEM_LIVEKIT=3g"
        echo "MEM_MINIO=1g";      echo "MEM_CENTRIFUGO=1g"; echo "MEM_REDIS=768m"
        echo "MEM_NGINX=256m";    echo "REDIS_MAXMEMORY=384mb"
        echo "REDIS_PUBSUB_HARD=48mb"; echo "REDIS_PUBSUB_SOFT=12mb"
        echo "PG_SHARED_BUFFERS=1GB";  echo "PG_EFFECTIVE_CACHE_SIZE=3GB"
        echo "PG_WORK_MEM=8MB";        echo "PG_MAINTENANCE_WORK_MEM=256MB"
        echo "PG_AUTOVACUUM_MAX_WORKERS=4"; echo "PG_AUTOVACUUM_COST_LIMIT=2000"
        echo "PG_GIN_PENDING_LIST_LIMIT=4MB"
    # Máy 15GB (MemTotal 14000-15999). Khe này trước đây rơi thẳng xuống hồ sơ 8GB vì
    # ngưỡng kế tiếp là 15000, bỏ không gần nửa máy — máy 15Gi báo MemTotal ~14.x GB là
    # ca thường gặp nhất, và cũng là cấu hình VPS production hiện tại.
    #
    # Không dùng lại được hồ sơ 16GB ở đây: tổng trần của nó là 14336MB, đặt trên máy
    # báo 15xxx MB thì chừa chưa tới 1GB cho hệ điều hành, Docker daemon và tiến trình
    # backup — phá đúng quy tắc ghi ở đầu hàm. Tổng ở bậc này là 11968MB: chừa 3.3GB
    # trên máy 15Gi, và vẫn ~2GB ở biên dưới. Vì cùng lý do đó, ngưỡng của hồ sơ 16GB
    # nâng 15000 → 16000: máy 16GB vật lý báo ~15.9GB nên nay nhận hồ sơ này, có phần
    # bảo thủ nhưng đúng hơn là để nó chừa 1.5GB cho cả hệ điều hành lẫn backup.
    elif [ "${ram_mb}" -ge 14000 ]; then
        echo "RESOURCE_PROFILE=15GB"
        echo "MEM_BACKEND=3584m"; echo "MEM_POSTGRES=3584m"; echo "MEM_LIVEKIT=2560m"
        echo "MEM_MINIO=768m";    echo "MEM_CENTRIFUGO=768m"; echo "MEM_REDIS=512m"
        echo "MEM_NGINX=192m";    echo "REDIS_MAXMEMORY=256mb"
        echo "REDIS_PUBSUB_HARD=32mb"; echo "REDIS_PUBSUB_SOFT=8mb"
        echo "PG_SHARED_BUFFERS=896MB"; echo "PG_EFFECTIVE_CACHE_SIZE=2688MB"
        echo "PG_WORK_MEM=8MB";         echo "PG_MAINTENANCE_WORK_MEM=256MB"
        echo "PG_AUTOVACUUM_MAX_WORKERS=4"; echo "PG_AUTOVACUUM_COST_LIMIT=2000"
        echo "PG_GIN_PENDING_LIST_LIMIT=2MB"
    # Máy 13GB (MemTotal 12000-13999). Cùng lý do với khe 15GB: bậc kế dưới là 7000, nên
    # một máy 13GiB (báo ~12.7GB) trước đây nhận hồ sơ 8GB và bỏ không hơn 6GB. Không
    # kéo dài hồ sơ 15GB xuống đây được: tổng trần của nó là 11968MB, đặt trên máy báo
    # 12000MB thì chừa chưa tới 100MB cho hệ điều hành. Tổng ở bậc này là 9760MB —
    # chừa 2.2GB ở biên dưới, ~3.1GB trên máy 13GiB thật.
    elif [ "${ram_mb}" -ge 12000 ]; then
        echo "RESOURCE_PROFILE=13GB"
        echo "MEM_BACKEND=3072m"; echo "MEM_POSTGRES=2816m"; echo "MEM_LIVEKIT=2048m"
        echo "MEM_MINIO=640m";    echo "MEM_CENTRIFUGO=640m"; echo "MEM_REDIS=384m"
        echo "MEM_NGINX=160m";    echo "REDIS_MAXMEMORY=192mb"
        echo "REDIS_PUBSUB_HARD=24mb"; echo "REDIS_PUBSUB_SOFT=6mb"
        echo "PG_SHARED_BUFFERS=704MB"; echo "PG_EFFECTIVE_CACHE_SIZE=2048MB"
        # 192MB thay vì 256MB của hồ sơ 15GB: 4 worker × 256MB cộng 80 connection ×
        # work_mem đã ăn gần hết 2112MB còn lại của Postgres sau shared_buffers.
        echo "PG_WORK_MEM=8MB";         echo "PG_MAINTENANCE_WORK_MEM=192MB"
        echo "PG_AUTOVACUUM_MAX_WORKERS=4"; echo "PG_AUTOVACUUM_COST_LIMIT=1500"
        echo "PG_GIN_PENDING_LIST_LIMIT=2MB"
    elif [ "${ram_mb}" -ge 7000 ]; then
        echo "RESOURCE_PROFILE=8GB"
        echo "MEM_BACKEND=2g";    echo "MEM_POSTGRES=1536m"; echo "MEM_LIVEKIT=1g"
        echo "MEM_MINIO=512m";    echo "MEM_CENTRIFUGO=384m"; echo "MEM_REDIS=256m"
        echo "MEM_NGINX=128m";    echo "REDIS_MAXMEMORY=128mb"
        echo "REDIS_PUBSUB_HARD=16mb"; echo "REDIS_PUBSUB_SOFT=4mb"
        echo "PG_SHARED_BUFFERS=384MB"; echo "PG_EFFECTIVE_CACHE_SIZE=1GB"
        echo "PG_WORK_MEM=6MB";         echo "PG_MAINTENANCE_WORK_MEM=128MB"
        echo "PG_AUTOVACUUM_MAX_WORKERS=3"; echo "PG_AUTOVACUUM_COST_LIMIT=1000"
        echo "PG_GIN_PENDING_LIST_LIMIT=2MB"
    elif [ "${ram_mb}" -ge 3500 ]; then
        echo "RESOURCE_PROFILE=4GB"
        echo "MEM_BACKEND=1280m"; echo "MEM_POSTGRES=768m";  echo "MEM_LIVEKIT=512m"
        echo "MEM_MINIO=256m";    echo "MEM_CENTRIFUGO=192m"; echo "MEM_REDIS=128m"
        echo "MEM_NGINX=64m";     echo "REDIS_MAXMEMORY=64mb"
        echo "REDIS_PUBSUB_HARD=8mb";  echo "REDIS_PUBSUB_SOFT=2mb"
        echo "PG_SHARED_BUFFERS=192MB"; echo "PG_EFFECTIVE_CACHE_SIZE=512MB"
        echo "PG_WORK_MEM=4MB";         echo "PG_MAINTENANCE_WORK_MEM=64MB"
        echo "PG_AUTOVACUUM_MAX_WORKERS=3"; echo "PG_AUTOVACUUM_COST_LIMIT=600"
        echo "PG_GIN_PENDING_LIST_LIMIT=2MB"
    else
        # Máy 2GB là dưới ngưỡng thoải mái của stack này. Tổng trần dưới đây là 1648m,
        # chừa ~400MB cho hệ điều hành + Docker daemon + sshd. Biên mỏng tới mức
        # install.sh BẮT BUỘC phải có swap (xem ensure_swap_for_small_ram): JVM lúc
        # khởi động và Postgres lúc VACUUM đều xin thêm bộ nhớ theo đợt ngắn, không
        # có swap thì đợt đó rơi thẳng vào OOM killer.
        echo "RESOURCE_PROFILE=2GB"
        echo "MEM_BACKEND=704m";  echo "MEM_POSTGRES=320m";  echo "MEM_LIVEKIT=256m"
        echo "MEM_MINIO=160m";    echo "MEM_CENTRIFUGO=96m";  echo "MEM_REDIS=64m"
        echo "MEM_NGINX=48m";     echo "REDIS_MAXMEMORY=32mb"
        echo "REDIS_PUBSUB_HARD=4mb";  echo "REDIS_PUBSUB_SOFT=1mb"
        # sticker-seed chờ Flyway xong mới chạy, tức đúng lúc backend nạp bộ nhớ nhiều
        # nhất — trần của nó cộng thẳng vào đỉnh khởi động.
        echo "MEM_INIT_TASKS=48m"; echo "MEM_STICKER_SEED=96m"
        echo "PG_SHARED_BUFFERS=80MB";  echo "PG_EFFECTIVE_CACHE_SIZE=256MB"
        echo "PG_WORK_MEM=2MB";         echo "PG_MAINTENANCE_WORK_MEM=32MB"
        # Mỗi autovacuum worker có thể xin tới maintenance_work_mem một lúc, nên số
        # worker × 32MB phải nằm gọn trong phần MEM_POSTGRES còn lại sau shared_buffers.
        echo "PG_AUTOVACUUM_MAX_WORKERS=2"; echo "PG_AUTOVACUUM_COST_LIMIT=400"
        echo "PG_GIN_PENDING_LIST_LIMIT=1MB"
    fi
}

# Tải nghiệp vụ đi kèm ngân sách RAM. Tách khỏi print_memory_budget vì đây là những
# con số của ỨNG DỤNG (pool, thread, trần upload) chứ không phải trần container —
# nhưng chúng phải đi cùng nhau: pool 30 connection trên một Postgres 320m, hay trần
# upload 200MB trên một heap 450MB, đều là cách chắc chắn để OOM.
print_workload_budget() {
    local ram_mb="$1"

    # Ngưỡng phải khớp print_memory_budget, không thì máy 14GB nhận trần RAM của hồ sơ
    # 14GB nhưng pool DB và trần upload của hồ sơ 8GB. Hồ sơ 14GB dùng chung ngân sách
    # tải với 16GB: heap ~2.5GB (3584m × 70%) thừa sức cho tệp 200MB, và 100 connection
    # trên một Postgres 3584m vẫn còn dư sau shared_buffers.
    if [ "${ram_mb}" -ge 14000 ]; then
        echo "JVM_MAX_RAM_PERCENT=70"
        echo "APP_DB_POOL_MAX=30";  echo "APP_DB_POOL_MIN_IDLE=5";  echo "PG_MAX_CONNECTIONS=100"
        echo "APP_PUSH_DISPATCH_CORE_SIZE=4"; echo "APP_PUSH_DISPATCH_MAX_SIZE=8"
        echo "APP_STORAGE_MAX_IMAGE_MB=20"; echo "APP_STORAGE_MAX_VIDEO_MB=100"
        echo "APP_STORAGE_MAX_FILE_MB=200"; echo "APP_STORAGE_MAX_AUDIO_MB=10"
        echo "APP_MULTIPART_MAX_FILE_SIZE=210MB"; echo "APP_MULTIPART_MAX_REQUEST_SIZE=210MB"
    # Hồ sơ 13GB giữ trần upload 200MB của bậc trên: heap ~2.1GB (3072m × 70%) nuốt một
    # tệp 200MB (bytes gốc + bản sao lúc đẩy lên MinIO ≈ 400MB) mà vẫn còn 80% chỗ. Pool
    # và max_connections thì hạ một bậc vì Postgres ở đây chỉ 2816m.
    elif [ "${ram_mb}" -ge 12000 ]; then
        echo "JVM_MAX_RAM_PERCENT=70"
        echo "APP_DB_POOL_MAX=25";  echo "APP_DB_POOL_MIN_IDLE=5";  echo "PG_MAX_CONNECTIONS=80"
        echo "APP_PUSH_DISPATCH_CORE_SIZE=4"; echo "APP_PUSH_DISPATCH_MAX_SIZE=8"
        echo "APP_STORAGE_MAX_IMAGE_MB=20"; echo "APP_STORAGE_MAX_VIDEO_MB=100"
        echo "APP_STORAGE_MAX_FILE_MB=200"; echo "APP_STORAGE_MAX_AUDIO_MB=10"
        echo "APP_MULTIPART_MAX_FILE_SIZE=210MB"; echo "APP_MULTIPART_MAX_REQUEST_SIZE=210MB"
    elif [ "${ram_mb}" -ge 7000 ]; then
        echo "JVM_MAX_RAM_PERCENT=70"
        echo "APP_DB_POOL_MAX=20";  echo "APP_DB_POOL_MIN_IDLE=4";  echo "PG_MAX_CONNECTIONS=60"
        echo "APP_PUSH_DISPATCH_CORE_SIZE=3"; echo "APP_PUSH_DISPATCH_MAX_SIZE=6"
        echo "APP_STORAGE_MAX_IMAGE_MB=20"; echo "APP_STORAGE_MAX_VIDEO_MB=100"
        echo "APP_STORAGE_MAX_FILE_MB=150"; echo "APP_STORAGE_MAX_AUDIO_MB=10"
        echo "APP_MULTIPART_MAX_FILE_SIZE=160MB"; echo "APP_MULTIPART_MAX_REQUEST_SIZE=160MB"
    elif [ "${ram_mb}" -ge 3500 ]; then
        echo "JVM_MAX_RAM_PERCENT=68"
        echo "APP_DB_POOL_MAX=12";  echo "APP_DB_POOL_MIN_IDLE=3";  echo "PG_MAX_CONNECTIONS=40"
        echo "APP_PUSH_DISPATCH_CORE_SIZE=2"; echo "APP_PUSH_DISPATCH_MAX_SIZE=4"
        echo "APP_STORAGE_MAX_IMAGE_MB=15"; echo "APP_STORAGE_MAX_VIDEO_MB=50"
        echo "APP_STORAGE_MAX_FILE_MB=50";  echo "APP_STORAGE_MAX_AUDIO_MB=10"
        echo "APP_MULTIPART_MAX_FILE_SIZE=60MB"; echo "APP_MULTIPART_MAX_REQUEST_SIZE=60MB"
    else
        # Trần upload là ràng buộc CỨNG, không phải sở thích: AttachmentService.upload()
        # gọi file.getBytes() → cả tệp nằm trong heap một lúc, và AvatarController cũng
        # vậy. Heap ở đây chỉ ~450MB, nên một tệp 200MB là OOM chắc chắn. 25MB giữ mức
        # dùng đỉnh (bytes gốc + bản sao lúc đẩy lên MinIO) quanh 50MB.
        echo "JVM_MAX_RAM_PERCENT=65"
        # Ba khoản ngoài heap phình tự do nếu không chặn, và cả ba đều tính vào trần
        # cgroup: metaspace, stack của mỗi thread, direct buffer. ExitOnOutOfMemoryError
        # để container chết dứt khoát rồi restart sạch, thay vì sống ngắc ngoải trong
        # vòng lặp GC — trạng thái đó khó chẩn đoán hơn nhiều so với một lần restart.
        echo "JVM_EXTRA_OPTS=-XX:MaxMetaspaceSize=160m -Xss512k -XX:MaxDirectMemorySize=64m -XX:+ExitOnOutOfMemoryError"
        echo "APP_DB_POOL_MAX=8";   echo "APP_DB_POOL_MIN_IDLE=2";  echo "PG_MAX_CONNECTIONS=25"
        echo "APP_PUSH_DISPATCH_CORE_SIZE=2"; echo "APP_PUSH_DISPATCH_MAX_SIZE=3"
        echo "APP_STORAGE_MAX_IMAGE_MB=10"; echo "APP_STORAGE_MAX_VIDEO_MB=25"
        echo "APP_STORAGE_MAX_FILE_MB=25";  echo "APP_STORAGE_MAX_AUDIO_MB=5"
        echo "APP_MULTIPART_MAX_FILE_SIZE=30MB"; echo "APP_MULTIPART_MAX_REQUEST_SIZE=30MB"
    fi
}

# CPU: tổng trần ĐƯỢC PHÉP vượt số nhân thật. CPU chia theo thời gian nên service rảnh
# nhường ngay cho service bận; đặt sát số nhân chỉ làm phí công suất lúc cao điểm.
# Backend và LiveKit được phần lớn nhất — fan-out push và mã hoá SRTP là hai chỗ cháy CPU.
#
# Máy ≤ 2 nhân dùng tỉ lệ RỘNG HƠN, không hẹp hơn. Tỉ lệ 0.4 trên máy 2 nhân cho LiveKit
# đúng 0.8 nhân — thấp hơn mức một cuộc gọi video 3 người cần, và trần cứng thì service
# không mượn thêm được kể cả khi cả máy đang rảnh. Trần cao + máy nhỏ chỉ có nghĩa "ai
# cần thì lấy", đó mới là điều mình muốn ở đây.
print_cpu_budget() {
    local cores="$1"
    local backend_ratio=0.4 livekit_ratio=0.4 postgres_ratio=0.25
    local minio_ratio=0.15 centrifugo_ratio=0.15 redis_ratio=0.1 nginx_ratio=0.1

    if [ "${cores}" -le 2 ]; then
        backend_ratio=0.6; livekit_ratio=0.75; postgres_ratio=0.4
        minio_ratio=0.25;  centrifugo_ratio=0.25; redis_ratio=0.15; nginx_ratio=0.15
    fi

    # Trần từng container không được vượt số nhân thật: Docker từ chối tạo container
    # với "range of CPUs is from 0.01 to N" và cả stack chết ngay từ dòng lệnh.
    share() {
        awk -v c="${cores}" -v ratio="$1" 'BEGIN {
            val = c * ratio;
            if (val > c) val = c;
            if (val < 0.1) val = 0.1;
            printf "%.1f", val
        }'
    }

    echo "CPU_BACKEND=$(share ${backend_ratio})"
    echo "CPU_LIVEKIT=$(share ${livekit_ratio})"
    echo "CPU_POSTGRES=$(share ${postgres_ratio})"
    echo "CPU_MINIO=$(share ${minio_ratio})"
    echo "CPU_CENTRIFUGO=$(share ${centrifugo_ratio})"
    echo "CPU_REDIS=$(share ${redis_ratio})"
    echo "CPU_NGINX=$(share ${nginx_ratio})"
}

print_resource_budget() {
    print_memory_budget "$1"
    print_cpu_budget "$2"
    print_workload_budget "$1"
}
