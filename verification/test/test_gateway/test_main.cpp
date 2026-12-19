#include <unity.h>
#define main regression_main
#include "../../../GatewayNode/test/host/test_stream.cpp"
#undef main

void setUp(void) {}
void tearDown(void) {}
static void test_gateway_regression(void) { TEST_ASSERT_EQUAL_INT(0, regression_main()); }
int main(void) {
    UNITY_BEGIN();
    RUN_TEST(test_gateway_regression);
    return UNITY_END();
}
