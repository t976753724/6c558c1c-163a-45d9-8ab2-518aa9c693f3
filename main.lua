-- 抖音图文发布模块
-- 功能：自动发布图文内容到抖音

-- 配置参数（从模块参数中读取）
local config = {
    -- 抖音包名
    douyin_package = "com.ss.android.ugc.aweme",
    -- 图片源目录（从参数读取）
    image_source_dir = params.photo_dir or params.image_dir or "images",
    -- 文案源目录（从参数读取）
    copywriting_dir = params.test_dir or params.text_dir or "copywriting",
    -- 每次发布的图片数量
    image_count = params.photo_count or params.image_count or 3,
    -- 发布后是否删除已使用的资源
    delete_used = params.delete or false,
    -- 操作间隔（毫秒）
    delay_short = 500,
    delay_medium = 1000,
    delay_long = 2000,
    delay_extra_long = 3000
}

-- 日志输出
local function log_step(step, message)
    log_info("[步骤" .. step .. "] " .. message)
end

-- 随机延迟
local function random_delay(min, max)
    local delay = math.random(min, max)
    sleep(delay)
    return delay
end

-- 等待节点出现
local function wait_for_node(value, attribute, timeout)
    timeout = timeout or 10
    local node = device.find_node(value, attribute, "contains", timeout)
    return node
end

-- 点击节点并等待
local function tap_node_and_wait(node, delay)
    delay = delay or config.delay_medium
    if node then
        device.tap_node(node)
        sleep(delay)
        return true
    end
    return false
end

-- 查找并点击节点
local function find_and_tap(value, attribute, timeout, delay)
    local node = wait_for_node(value, attribute, timeout or 5)
    if node then
        return tap_node_and_wait(node, delay)
    end
    return false
end

-- ========================================
-- 步骤1: 重启抖音
-- ========================================
local function restart_douyin()
    log_step(1, "重启抖音...")

    -- 强制停止抖音
    device.stop_app(config.douyin_package)
    sleep(config.delay_long)

    -- 重新启动抖音
    local success = device.start_app(config.douyin_package, true)
    if not success then
        log_error("启动抖音失败")
        return false
    end

    -- 等待抖音启动完成（等待首页加载）
    sleep(config.delay_extra_long)

    -- 检查是否在首页（查找底部导航栏的"首页"或"推荐"）
    local home_node = device.find_node("首页", "text", "contains", 15)
    if not home_node then
        home_node = device.find_node("推荐", "text", "contains", 10)
    end

    if home_node then
        log_success("抖音启动成功，已进入首页")
        return true
    else
        log_warning("等待首页加载...")
        sleep(config.delay_extra_long)
        return true
    end
end

-- ========================================
-- 步骤2: 进入个人中心并检查登录状态
-- ========================================
local function enter_profile_and_check_login()
    log_step(2, "进入个人中心...")

    -- 点击"我"按钮进入个人中心
    local me_node = device.find_node("我，按钮", "desc", "contains", 5)
    if not me_node then
        me_node = device.find_node("我", "text", "exact", 5)
    end

    if not me_node then
        log_error("未找到'我'按钮")
        return false
    end

    device.tap_node(me_node)
    sleep(config.delay_long)

    -- 检查登录状态
    -- 已登录用户会显示"去发布"按钮，未登录用户会显示登录提示
    local publish_node = device.find_node("去发布", "text", "contains", 5)

    if publish_node then
        log_success("已登录，可以发布内容")
        return true
    end

    -- 检查是否有登录提示
    local login_node = device.find_node("登录", "text", "contains", 3)
    if login_node then
        log_error("未登录，请先手动登录抖音账号")
        return false
    end

    -- 再次尝试查找个人中心特征
    local profile_node = device.find_node("编辑资料", "text", "contains", 5)
    if profile_node then
        log_success("已登录，可以发布内容")
        return true
    end

    log_warning("无法确认登录状态，继续执行...")
    return true
end

-- ========================================
-- 步骤3: 清空相册
-- ========================================
local function clear_album()
    log_step(3, "清空相册...")

    -- 清空 /storage/emulated/0/DCIM/MY 目录下的媒体
    local count = device.album_clear(true, false)  -- 删除文件，不包含视频

    log_info("已清空相册，删除了 " .. tostring(count) .. " 个文件")
    sleep(config.delay_medium)

    return true
end

-- ========================================
-- 步骤4: 随机抽取并上传图片
-- ========================================
local function upload_random_images()
    log_step(4, "随机抽取并上传图片...")

    -- 获取本地图片列表
    local photo_files = dir.get_files(config.image_source_dir, "*", false)
    local all_images = {}

    if photo_files.success and photo_files.count > 0 then
        log_info("找到 " .. photo_files.count .. " 个文件")

        for i = 0, photo_files.count - 1 do
            local file_info = path.get_info(photo_files.files[i])
            if file_info.success then
                table.insert(all_images, {
                    name = file_info.filename,
                    path = photo_files.files[i]
                })
                log_info("已加载图片: " .. file_info.filename)
            end
        end
    end

    if #all_images == 0 then
        log_error("未找到可用图片，请确保 " .. config.image_source_dir .. " 目录下有图片文件")
        return nil
    end

    log_info("共找到 " .. #all_images .. " 张图片")

    -- 随机选择指定数量的图片
    local selected_images = {}
    local count = math.min(config.image_count, #all_images)

    for i = 1, count do
        local rand_index = math.random(1, #all_images)
        table.insert(selected_images, all_images[rand_index])
        table.remove(all_images, rand_index)
    end

    log_info("随机选择了 " .. #selected_images .. " 张图片")

    -- 上传图片到相册
    for i, img in ipairs(selected_images) do
        log_info("上传图片 " .. i .. "/" .. #selected_images .. ": " .. img.name)

        if device.album_upload(img.path) then
            log_success("图片上传成功: " .. img.name)
        else
            log_error("上传图片失败: " .. img.name)
            return nil
        end

        sleep(config.delay_short)
    end

    log_success("图片上传完成")
    return selected_images
end

-- ========================================
-- 步骤5: 刷新相册
-- ========================================
local function refresh_album()
    log_step(5, "刷新相册...")

    -- 使用 album_refresh 刷新
    device.album_refresh("/storage/emulated/0/DCIM/MY", true)
    sleep(config.delay_medium)

    -- 使用 ADB 广播刷新媒体库
    device.run_adb("shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///storage/emulated/0/DCIM/MY")
    sleep(config.delay_long)

    log_success("相册刷新完成")
    return true
end

-- ========================================
-- 步骤6: 随机抽取文案
-- ========================================
local function get_random_copywriting()
    log_step(6, "随机抽取文案...")

    -- 从文案目录获取所有txt文件
    local text_files = dir.get_files(config.copywriting_dir, "*.txt", false)
    local text_contents = {}

    if text_files.success and text_files.count > 0 then
        log_info("找到 " .. text_files.count .. " 个文案文件")

        for i = 0, text_files.count - 1 do
            local file_info = path.get_info(text_files.files[i])
            if file_info.success then
                local content = file.read_text(text_files.files[i])
                if content and content ~= "" then
                    table.insert(text_contents, {
                        name = file_info.filename,
                        content = content,
                        path = text_files.files[i]
                    })
                    log_info("已加载文案: " .. file_info.filename)
                end
            end
        end
    end

    if #text_contents == 0 then
        log_warning("文案目录为空或不存在，将不设置标题和描述")
        return nil, nil, nil
    end

    -- 随机选择一个文案
    local selected_text = text_contents[math.random(1, #text_contents)]
    log_info("选中文案文件: " .. selected_text.name)

    -- 解析文案：多行时第一行是标题，后面是内容；一行时只是内容
    local lines = {}
    for line in string.gmatch(selected_text.content, "[^\r\n]+") do
        if line and line:gsub("%s+", "") ~= "" then
            table.insert(lines, line)
        end
    end

    local title = nil
    local description = nil

    if #lines == 1 then
        -- 只有一行，作为内容（描述）
        description = lines[1]
        log_info("文案只有正文")
    elseif #lines > 1 then
        -- 多行，第一行是标题，后面是内容
        title = lines[1]
        description = ""
        for i = 2, #lines do
            if i > 2 then
                description = description .. "\n"
            end
            description = description .. lines[i]
        end
        log_info("文案分为标题和正文")
    end

    log_info("选中文案:")
    if title then
        log_info("  标题: " .. title)
    end
    if description then
        log_info("  内容: " .. description:sub(1, 50) .. (description:len() > 50 and "..." or ""))
    end

    return title, description, selected_text.path
end

-- ========================================
-- 步骤7: 点击发布按钮
-- ========================================
local function click_publish_button()
    log_step(7, "点击发布按钮...")

    -- 直接点击底部的拍摄按钮
    local camera_node = device.find_node("拍摄，按钮", "desc", "contains", 5)
    if camera_node then
        device.tap_node(camera_node)
        sleep(config.delay_long)
        log_info("点击了拍摄按钮")
    else
        log_error("未找到拍摄按钮")
        return false
    end

    -- 处理可能弹出的权限请求对话框
    sleep(config.delay_medium)
    local allow_node = device.find_node("允许访问全部", "text", "contains", 3)
    if allow_node then
        device.tap_node(allow_node)
        sleep(config.delay_medium)
        log_info("已授权相册访问权限")
    end

    -- 如果弹出选择发布类型的界面，选择相册/图片
    local album_node = device.find_node("相册", "text", "contains", 3)
    if album_node then
        device.tap_node(album_node)
        sleep(config.delay_medium)
        log_info("选择了相册")
    end

    return true
end

-- ========================================
-- 步骤8: 选择图片
-- ========================================
local function select_images(image_count)
    log_step(8, "选择图片...")

    -- 等待相册列表加载
    sleep(config.delay_long)

    -- 查找未选中的图片元素
    local unselected_items = device.find_nodes(", 未选中", "desc", "contains", 5)

    if not unselected_items or #unselected_items == 0 then
        log_error("未找到可选择的图片")
        return false
    end

    log_info("找到 " .. #unselected_items .. " 个未选中的图片")

    -- 点击选中前N张图片
    local selected_count = 0
    for i, item in ipairs(unselected_items) do
        if selected_count >= image_count then
            break
        end

        device.tap_node(item)
        sleep(config.delay_short)
        selected_count = selected_count + 1
        log_info("选中第 " .. selected_count .. " 张图片")
    end

    if selected_count == 0 then
        log_error("未能选中任何图片")
        return false
    end

    log_success("共选中 " .. selected_count .. " 张图片")
    return selected_count > 0
end

-- ========================================
-- 步骤9: 点击下一步
-- ========================================
local function click_next_step()
    log_step(9, "点击下一步...")

    local next_node = device.find_node("下一步", "text", "contains", 5)
    if not next_node then
        next_node = device.find_node("下一步", "desc", "contains", 5)
    end

    if next_node then
        device.tap_node(next_node)
        sleep(config.delay_long)
        log_success("点击了下一步")
        return true
    else
        log_error("未找到下一步按钮")
        return false
    end
end

-- ========================================
-- 步骤10: 设置标题和描述
-- ========================================
local function set_title_and_description(title, description)
    log_step(10, "设置标题和描述...")

    -- 等待编辑页面加载
    sleep(config.delay_long)

    -- 再次点击下一步（如果还在图片编辑页面）
    local next_node = device.find_node("下一步", "text", "contains", 3)
    if next_node then
        device.tap_node(next_node)
        sleep(config.delay_long)
    end

    -- 设置标题
    if title and title ~= "" then
        local title_node = device.find_node("添加标题", "text", "contains", 5)
        if title_node then
            device.tap_node(title_node)
            sleep(config.delay_medium)

            -- 输入标题
            device.input_text(title)
            sleep(config.delay_short)

            -- 点击空白区域关闭键盘或确认
            device.press_key("back")
            sleep(config.delay_short)

            log_info("已设置标题")
        else
            log_warning("未找到标题输入框")
        end
    end

    -- 设置描述/内容
    if description and description ~= "" then
        local desc_node = device.find_node("添加作品描述", "text", "contains", 5)
        if desc_node then
            device.tap_node(desc_node)
            sleep(config.delay_medium)

            -- 输入描述
            device.input_text(description)
            sleep(config.delay_short)

            -- 关闭键盘
            device.press_key("back")
            sleep(config.delay_short)

            log_info("已设置描述")
        else
            log_warning("未找到描述输入框")
        end
    end

    log_success("标题和描述设置完成")
    return true
end

-- ========================================
-- 步骤11: 点击发布
-- ========================================
local function submit_publish()
    log_step(11, "点击发布...")

    -- 查找"发作品"按钮
    local publish_btn = device.find_node("发作品", "text", "contains", 5)
    if not publish_btn then
        publish_btn = device.find_node("发作品", "desc", "contains", 5)
    end

    if publish_btn then
        device.tap_node(publish_btn)
        log_info("点击了发作品按钮")
        sleep(config.delay_extra_long)

        -- 检查是否发布成功
        local success_node = device.find_node("发布成功", "text", "contains", 10)
        if success_node then
            log_success("发布成功！")
            return true
        end

        -- 检查是否回到个人中心
        local profile_node = device.find_node("去发布", "text", "contains", 5)
        if profile_node then
            log_success("发布完成，已返回个人中心")
            return true
        end

        log_warning("发布操作已执行，请检查发布状态")
        return true
    else
        log_error("未找到发作品按钮")
        return false
    end
end

-- ========================================
-- 步骤12: 清理已使用的资源
-- ========================================
local function cleanup_used_resources(used_images, used_copywriting_path)
    log_step(12, "清理已使用的资源...")

    if not config.delete_used then
        log_info("未启用删除，跳过清理")
        return true
    end

    -- 删除已使用的图片
    if used_images then
        for _, img in ipairs(used_images) do
            if file.delete(img.path) then
                log_success("已删除图片: " .. img.name)
            else
                log_warning("删除图片失败: " .. img.name)
            end
        end
    end

    -- 删除已使用的文案文件
    if used_copywriting_path then
        if file.delete(used_copywriting_path) then
            log_success("已删除文案文件: " .. used_copywriting_path)
        else
            log_warning("删除文案文件失败: " .. used_copywriting_path)
        end
    end

    log_success("资源清理完成")
    return true
end

-- ========================================
-- 主流程
-- ========================================
local function main()
    log_info("========================================")
    log_info("抖音图文发布模块开始执行")
    log_info("设备: " .. device.name .. " (" .. device.model .. ")")
    log_info("========================================")

    -- 初始化随机数种子
    math.randomseed(get_timestamp())

    -- 步骤1: 重启抖音
    if not restart_douyin() then
        return { success = false, message = "重启抖音失败" }
    end

    -- 步骤2: 进入个人中心并检查登录状态
    if not enter_profile_and_check_login() then
        return { success = false, message = "未登录或进入个人中心失败" }
    end

    -- 步骤3: 清空相册
    if not clear_album() then
        return { success = false, message = "清空相册失败" }
    end

    -- 步骤4: 随机抽取并上传图片
    local used_images = upload_random_images()
    if not used_images then
        return { success = false, message = "上传图片失败" }
    end

    -- 步骤5: 刷新相册
    if not refresh_album() then
        return { success = false, message = "刷新相册失败" }
    end

    -- 步骤6: 随机抽取文案
    local title, description, copywriting_path = get_random_copywriting()

    -- 步骤7: 点击发布按钮
    if not click_publish_button() then
        return { success = false, message = "点击发布按钮失败" }
    end

    -- 步骤8: 选择图片
    if not select_images(#used_images) then
        return { success = false, message = "选择图片失败" }
    end

    -- 步骤9: 点击下一步
    if not click_next_step() then
        return { success = false, message = "点击下一步失败" }
    end

    -- 步骤10: 设置标题和描述
    if not set_title_and_description(title, description) then
        log_warning("设置标题和描述时遇到问题，继续执行...")
    end

    -- 步骤11: 点击发布
    if not submit_publish() then
        return { success = false, message = "发布失败" }
    end

    -- 步骤12: 清理已使用的资源
    cleanup_used_resources(used_images, copywriting_path)

    log_info("========================================")
    log_success("抖音图文发布完成！")
    log_info("========================================")

    return {
        success = true,
        message = "抖音图文发布成功",
        images_count = #used_images,
        title = title,
        description = description and description:sub(1, 50) or nil
    }
end

-- 执行主流程
return main()
