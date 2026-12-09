const path = require('path');

exports.capabilities = {
  platformName: 'Android',
  'appium:automationName': 'UiAutomator2',
  'appium:deviceName': process.env.ANDROID_DEVICE_NAME || 'Android Emulator',
  'appium:appPackage': 'com.sai.marg',
  'appium:appActivity': 'com.sai.marg.MainActivity',
  'appium:app': path.resolve(__dirname, '..', 'app-release.apk'),
  'appium:noReset': true,
  'appium:newCommandTimeout': 180,
};

exports.appiumConfig = {
  hostname: process.env.APPIUM_HOST || '127.0.0.1',
  port: Number(process.env.APPIUM_PORT || 4723),
  path: '/',
  logLevel: 'warn',
};
