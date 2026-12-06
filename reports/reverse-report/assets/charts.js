/* 有道词典笔 X7 排查报告 —— 图表与图示脚本 */
(function () {
  var style = getComputedStyle(document.documentElement);
  var accent  = style.getPropertyValue('--accent').trim();
  var accent2 = style.getPropertyValue('--accent2').trim();
  var ink     = style.getPropertyValue('--ink').trim();
  var muted   = style.getPropertyValue('--muted').trim();
  var rule    = style.getPropertyValue('--rule').trim();
  var bg2     = style.getPropertyValue('--bg2').trim();

  /* ---------- 图 2：各轮候选规模（对数刻度横向条形图） ---------- */
  var el = document.getElementById('chart-candidates');
  if (el && window.echarts) {
    var chart = echarts.init(el, null, { renderer: 'svg' });

    var labels = [
      '规则扩展',
      '全 4–8 位数字',
      'rockyou 原表',
      '型号变形',
      '定向词根'
    ];
    var values = [
      1307794764,
      111110000,
      14344390,
      17610,
      3078
    ];

    function fmt(v) {
      if (v >= 1e8) return (v / 1e8).toFixed(2).replace(/\.?0+$/, '') + ' 亿';
      if (v >= 1e4) return (v / 1e4).toFixed(1).replace(/\.0$/, '') + ' 万';
      return String(v);
    }

    chart.setOption({
      animation: false,
      grid: { left: 110, right: 90, top: 24, bottom: 44 },
      tooltip: {
        trigger: 'axis',
        axisPointer: { type: 'shadow' },
        appendToBody: true,
        backgroundColor: bg2,
        borderColor: rule,
        textStyle: { color: ink, fontSize: 12 },
        formatter: function (p) {
          var d = p[0];
          return d.name + '<br/><b>' + d.value.toLocaleString() + '</b> 个候选';
        }
      },
      xAxis: {
        type: 'log',
        min: 1000,
        axisLine: { lineStyle: { color: rule } },
        axisTick: { show: false },
        splitLine: { lineStyle: { color: rule, type: 'dashed' } },
        axisLabel: {
          color: muted,
          fontSize: 11,
          formatter: function (v) { return fmt(v); }
        },
        name: '候选数量（对数刻度）',
        nameLocation: 'middle',
        nameGap: 30,
        nameTextStyle: { color: muted, fontSize: 11 }
      },
      yAxis: {
        type: 'category',
        data: labels,
        axisLine: { lineStyle: { color: ink } },
        axisTick: { show: false },
        axisLabel: { color: ink, fontSize: 12 }
      },
      series: [{
        type: 'bar',
        data: values.map(function (v, i) {
          return {
            value: v,
            itemStyle: {
              color: i === 0 ? accent2 : accent,
              borderRadius: [0, 2, 2, 0]
            }
          };
        }),
        barWidth: '52%',
        label: {
          show: true,
          position: 'right',
          color: ink,
          fontSize: 11.5,
          fontWeight: 700,
          formatter: function (p) { return fmt(p.value); }
        }
      }]
    });

    window.addEventListener('resize', function () { chart.resize(); });
  }

  /* ---------- 图 1：Mermaid 认证拦截结构 ---------- */
  if (window.mermaid) {
    mermaid.initialize({
      startOnLoad: false,
      theme: 'neutral',
      securityLevel: 'loose',
      fontFamily: "'InstrumentSans','Microsoft YaHei','PingFang SC',sans-serif",
      flowchart: { curve: 'basis', padding: 16 }
    });
    mermaid.run({ querySelector: '.mermaid' });
  }
})();
