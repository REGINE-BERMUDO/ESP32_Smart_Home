#include <unity.h>
#define main regression_main
#include "../../../SensorNode/test/host/test_ldr.c"
#undef main

void setUp(void) {}
void tearDown(void) {}
static void test_sensor_regression(void) { TEST_ASSERT_EQUAL_INT(0, regression_main()); }
int main(void) {
    UNITY_BEGIN();
    RUN_TEST(test_sensor_regression);
    return UNITY_END();
}
