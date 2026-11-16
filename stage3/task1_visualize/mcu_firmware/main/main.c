/*
 * S1 脑干层固件 · micro-ROS 简单数据传输（起步版）
 * 骨架取自官方 micro_ros_espidf_component humble 例程 int32_publisher
 *
 * 当前功能：定时发布一个 std_msgs/Int32 计数器话题（验证 MCU→Agent→上位机链路）
 * 扩展位：见 micro_ros_task() 中 TODO —— 增加 /odom、/imu 发布器
 *
 * 配套脚本（在 mcu_firmware/ 目录下执行）：
 *   bash scripts/02_build.sh       编译
 *   bash scripts/03_flash.sh       烧录
 *   bash scripts/05_run_agent.sh   上位机 Agent
 *   bash scripts/06_verify.sh      链路验证
 */
#include <string.h>
#include <stdio.h>
#include <unistd.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_log.h"
#include "esp_system.h"
#include "esp_chip_info.h"
#include "esp_spi_flash.h"

#include <uros_network_interfaces.h>
#include <rcl/rcl.h>
#include <rcl/error_handling.h>
#include <std_msgs/msg/int32.h>
#include <rclc/rclc.h>
#include <rclc/executor.h>

#ifdef CONFIG_MICRO_ROS_ESP_XRCE_DDS_MIDDLEWARE
#include <rmw_microros/rmw_microros.h>
#endif

#define RCCHECK(fn) { rcl_ret_t temp_rc = fn; if((temp_rc != RCL_RET_OK)){printf("Failed status on line %d: %d. Aborting.\n",__LINE__,(int)temp_rc);vTaskDelete(NULL);}}
#define RCSOFTCHECK(fn) { rcl_ret_t temp_rc = fn; if((temp_rc != RCL_RET_OK)){printf("Failed status on line %d: %d. Continuing.\n",__LINE__,(int)temp_rc);}}

#define PUBLISH_PERIOD_MS 1000                 /* 发布周期 1s（链路验证够用；odom 建议 20ms） */
#define TOPIC_NAME        "microros_status"    /* 话题名：上位机 ros2 topic echo 验证用 */
#define NODE_NAME         "s1_brainstem"       /* 节点名：三层图中脑干层 */

rcl_publisher_t publisher;
std_msgs__msg__Int32 msg;

void timer_callback(rcl_timer_t * timer, int64_t last_call_time)
{
	RCLC_UNUSED(last_call_time);
	if (timer != NULL) {
		printf("Publishing [%s]: %d\n", TOPIC_NAME, (int) msg.data);
		RCSOFTCHECK(rcl_publish(&publisher, &msg, NULL));
		msg.data++;
	}
}

void micro_ros_task(void * arg)
{
	rcl_allocator_t allocator = rcl_get_default_allocator();
	rclc_support_t support;

	rcl_init_options_t init_options = rcl_get_zero_initialized_init_options();
	RCCHECK(rcl_init_options_init(&init_options, allocator));

#ifdef CONFIG_MICRO_ROS_ESP_XRCE_DDS_MIDDLEWARE
	rmw_init_options_t* rmw_options = rcl_init_options_get_rmw_init_options(&init_options);

	/* 仅 WiFi/UDP 路线生效（menuconfig 里填 Agent IP/端口）；串口路线自动忽略 */
	RCCHECK(rmw_uros_options_set_udp_address(CONFIG_MICRO_ROS_AGENT_IP, CONFIG_MICRO_ROS_AGENT_PORT, rmw_options));
#endif

	/* 创建 support / 节点 */
	RCCHECK(rclc_support_init_with_options(&support, 0, NULL, &init_options, &allocator));

	rcl_node_t node;
	RCCHECK(rclc_node_init_default(&node, NODE_NAME, "", &support));

	/* 发布器：std_msgs/Int32 @ microros_status */
	RCCHECK(rclc_publisher_init_default(
		&publisher,
		&node,
		ROSIDL_GET_MSG_TYPE_SUPPORT(std_msgs, msg, Int32),
		TOPIC_NAME));

	/* TODO 扩展 /odom /imu：
	   1) 顶部 #include <nav_msgs/msg/odometry.h> <sensor_msgs/msg/imu.h>
	   2) 照上面再建两个 publisher（rclc_publisher_init_default）
	   3) 在 timer_callback 里填数据后 publish；odom 建议 20ms 周期
	*/

	/* 定时器 + 执行器 */
	rcl_timer_t timer;
	RCCHECK(rclc_timer_init_default(
		&timer,
		&support,
		RCL_MS_TO_NS(PUBLISH_PERIOD_MS),
		timer_callback));

	rclc_executor_t executor;
	RCCHECK(rclc_executor_init(&executor, &support.context, 1, &allocator));
	RCCHECK(rclc_executor_add_timer(&executor, &timer));

	msg.data = 0;
	printf("[%s] micro-ROS 就绪，开始发布 %s\n", NODE_NAME, TOPIC_NAME);

	while(1){
		rclc_executor_spin_some(&executor, RCL_MS_TO_NS(100));
		usleep(10000);
	}

	/* 释放资源（正常不会走到） */
	RCCHECK(rcl_publisher_fini(&publisher, &node));
	RCCHECK(rcl_node_fini(&node));

	vTaskDelete(NULL);
}

void app_main(void)
{
	/* 芯片信息（串口监控可见，确认固件已跑起来） */
	esp_chip_info_t chip_info;
	esp_chip_info(&chip_info);
	printf("== s1_brainstem 固件启动 ==\n");
	printf("芯片目标: %s | 核数: %d | Flash: %ld MB\n",
	       CONFIG_IDF_TARGET,
	       (int) chip_info.cores,
	       (long)(spi_flash_get_chip_size() / (1024 * 1024)));

#if defined(CONFIG_MICRO_ROS_ESP_NETIF_WLAN) || defined(CONFIG_MICRO_ROS_ESP_NETIF_ENET)
	ESP_ERROR_CHECK(uros_network_interface_initialize());
#endif

	/* micro-ROS 任务钉在 APP_CPU，PRO_CPU 留给 WiFi 协议栈 */
	xTaskCreate(micro_ros_task,
	            "uros_task",
	            CONFIG_MICRO_ROS_APP_STACK,
	            NULL,
	            CONFIG_MICRO_ROS_APP_TASK_PRIO,
	            NULL);
}
