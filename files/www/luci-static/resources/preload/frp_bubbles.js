'use strict';
'require baseclass';

/* Frp-GDQ 小气泡特效加载器：LuCI 会自动加载 resources/preload 下的类，
   这里把气泡样式表挂到每个页面。不动主题本体文件。 */
return baseclass.extend({
	__init__: function() {
		document.querySelector('head').appendChild(E('link', {
			'rel': 'stylesheet',
			'href': L.resource('frp_bubbles.css')
		}));
	}
});
