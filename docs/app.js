(function () {
  var viewButtons = document.querySelectorAll('[data-view-target]');
  var viewWorkspace = document.getElementById('view-workspace');
  var viewServices = document.getElementById('view-services');

  viewButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      var target = btn.getAttribute('data-view-target');
      viewButtons.forEach(function (b) {
        b.classList.toggle('active', b === btn);
      });
      if (viewWorkspace && viewServices) {
        viewWorkspace.classList.toggle('active', target === 'workspace');
        viewServices.classList.toggle('active', target === 'services');
      }
    });
  });

  var macWindow = document.getElementById('mac-window');
  var themeButtons = document.querySelectorAll('[data-theme-target]');
  themeButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      var theme = btn.getAttribute('data-theme-target');
      themeButtons.forEach(function (b) {
        b.classList.toggle('active', b === btn);
      });
      if (macWindow && theme) {
        macWindow.setAttribute('data-mock-theme', theme);
      }
    });
  });

  document.querySelectorAll('.copy-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var selector = btn.getAttribute('data-copy');
      var target = selector ? document.querySelector(selector) : null;
      if (!target) {
        return;
      }
      var text = target.textContent ? target.textContent.trim() : '';
      if (!text || !navigator.clipboard) {
        return;
      }
      navigator.clipboard.writeText(text).then(function () {
        var original = btn.textContent;
        btn.textContent = 'Copied!';
        setTimeout(function () {
          btn.textContent = original;
        }, 1600);
      });
    });
  });
})();
